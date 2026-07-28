class SendSmsJob
  include Sidekiq::Job

  SEND_LOCK_RELEASE_SCRIPT = <<~LUA.freeze
    if redis.call("GET", KEYS[1]) == ARGV[1] then
      return redis.call("DEL", KEYS[1])
    end
    return 0
  LUA

  sidekiq_options retry: Sms::Provider::RETRY_COUNT, queue: Sms::Provider::QUEUE

  sidekiq_retries_exhausted do |job, exception|
    handle_retries_exhausted(job, exception)
  end

  def self.handle_retries_exhausted(job, exception)
    business = BusinessRepository.find_by_id(job["args"].first)
    notification = business && NotificationRepository.find_for_business(business, job["args"].second)
    return unless notification

    NotificationRepository.update!(
      business: notification.business,
      notification:,
      attributes: {
        status: :failed,
        failure_reason: Sms::Errors.retries_exhausted(error_class: exception.class.name).message,
      },
    )
    SentryReporter.capture(exception, notification:, event_type: notification.stripe_event_type)
  end

  def perform(business_id, notification_id)
    business = BusinessRepository.find_by_id(business_id)
    notification = business && NotificationRepository.find_for_business(business, notification_id)
    return unless notification&.pending? || notification&.waiting_for_credit?
    lock = acquire_send_lock(notification.id)
    raise SmsProvider::TemporaryError, Sms::Provider::SEND_LOCK_UNAVAILABLE unless lock

    begin
      return unless reserve_demo_credit(notification)
      return unless notification.reload.pending?

      NotificationRepository.increment_attempts!(business: notification.business, notification:)
      result = Timeout.timeout(SmsProvider.timeout_seconds) do
        SmsSenderFactory.call(
          notification:,
          idempotency_key: "#{Sms::Provider::IDEMPOTENCY_KEY_PREFIX}#{notification.id}",
        )
      end

      NotificationRepository.update!(
        business: notification.business,
        notification:,
        attributes: {
          status: :sent,
          provider_message_id: result.provider_message_id,
          sent_at: Time.current,
          failure_reason: nil,
        },
      )
    ensure
      release_send_lock(lock)
    end
  rescue SmsProvider::PermanentError => e
    mark_failed(notification, e)
  rescue SmsProvider::TemporaryError, Timeout::Error, Net::OpenTimeout, Net::ReadTimeout => e
    SentryReporter.capture(e, notification:, event_type: notification.stripe_event_type) if notification
    raise
  end

  private

  def mark_failed(notification, _exception)
    NotificationRepository.update!(
      business: notification.business,
      notification:,
      attributes: {
        status: :failed,
        failure_reason: Sms::Errors.delivery_failed.message,
      },
    )
  end

  def reserve_demo_credit(notification)
    reserved = false
    NotificationRepository.transaction do
      BusinessRepository.with_lock(notification.business) do
        NotificationRepository.with_lock(business: notification.business, notification:) do
          if notification.credit_consumed_at.present?
            NotificationRepository.update!(
              business: notification.business,
              notification:,
              attributes: { status: :pending },
            ) unless notification.pending?
            reserved = true
          elsif BusinessRepository.reserve_demo_credit!(notification.business)
            NotificationRepository.update!(
              business: notification.business,
              notification:,
              attributes: {
                status: :pending,
                credit_consumed_at: Time.current,
              },
            )
            reserved = true
          else
            NotificationRepository.update!(
              business: notification.business,
              notification:,
              attributes: {
                status: :waiting_for_credit,
                failure_reason: Notifications::DemoCredit::INSUFFICIENT_REASON,
                sms_enqueued_at: nil,
                sms_job_id: nil,
              },
            )
          end
        end
      end
    end
    reserved
  end

  def acquire_send_lock(notification_id)
    key = "#{Sms::Provider::SEND_LOCK_KEY_PREFIX}#{notification_id}"
    token = SecureRandom.hex(16)
    acquired = Sidekiq.redis do |redis|
      redis.set(key, token, "nx", "ex", SmsProvider.timeout_seconds.to_i + 30)
    end
    acquired ? [ key, token ] : nil
  end

  def release_send_lock(lock)
    key, token = lock
    Sidekiq.redis do |redis|
      redis.call("EVAL", SEND_LOCK_RELEASE_SCRIPT, 1, key, token)
    end
  end
end
