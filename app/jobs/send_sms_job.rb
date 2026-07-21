class SendSmsJob
  include Sidekiq::Job

  sidekiq_options retry: 5, queue: "default"

  sidekiq_retries_exhausted do |job, exception|
    handle_retries_exhausted(job, exception)
  end

  def self.handle_retries_exhausted(job, exception)
    notification = Notification.find_by(id: job["args"].first)
    return unless notification

    notification.update!(
      status: :failed,
      failure_reason: Sms::Errors.retries_exhausted(error_class: exception.class.name).message,
    )
    SentryReporter.capture(exception, notification:, event_type: Stripe::EventType::SMS_PAYMENT_SUCCEEDED)
  end

  def perform(notification_id)
    notification = Notification.find_by(id: notification_id)
    return unless notification&.pending?

    notification.increment!(:attempts)
    result = Timeout.timeout(SmsProvider.timeout_seconds) do
      SmsSenderFactory.call(
        notification:,
        idempotency_key: "notification:#{notification.id}",
      )
    end

    notification.update!(
      status: :sent,
      provider_message_id: result.provider_message_id,
      sent_at: Time.current,
      failure_reason: nil,
    )
  rescue SmsProvider::PermanentError => e
    mark_failed(notification, e)
  rescue SmsProvider::TemporaryError, Timeout::Error, Net::OpenTimeout, Net::ReadTimeout => e
    SentryReporter.capture(e, notification:, event_type: Stripe::EventType::SMS_PAYMENT_SUCCEEDED) if notification
    raise
  end

  private

  def mark_failed(notification, exception)
    notification.update!(
      status: :failed,
      failure_reason: Sms::Errors.delivery_failed(reason: exception.message).message,
    )
  end
end
