class NotificationCreditRetry
  Result = Data.define(:queued_count, :skipped_count, :remaining_count, :expired_count)

  def self.call(notification:, business:, automatic: false)
    new(notification:, business:, automatic:).call
  end

  def self.call_all(business:, automatic: false)
    new(business:, automatic:).call_all
  end

  def initialize(business:, notification: nil, automatic: false)
    @business = business
    @notification = notification
    @automatic = automatic
  end

  def call
    NotificationRepository.reconcile_unstarted_pending_for_credit!(@business)
    notification = NotificationRepository.find_for_business!(@business, @notification.id)
    return empty_result(skipped_count: 1) unless eligible?(notification)

    queued = false
    BusinessRepository.with_lock(@business) do
      queued = queue_capacity.positive? && queue(notification, delay_seconds: 0)
    end

    Result.new(
      queued_count: queued ? 1 : 0,
      skipped_count: queued ? 0 : 1,
      remaining_count: waiting_count,
      expired_count: queued ? 0 : expired_count,
    )
  end

  def call_all
    return empty_result if @automatic && !@business.auto_send_credit_waiting_sms?

    NotificationRepository.reconcile_unstarted_pending_for_credit!(@business)
    queued_count = 0
    skipped_count = 0
    expired_count = 0

    BusinessRepository.with_lock(@business) do
      candidates = NotificationRepository
        .eligible_waiting_for_credit_for_business(
          @business,
          max_age_seconds: @business.credit_waiting_max_age_seconds,
        )
        .limit(queue_capacity)
        .to_a

      candidates.each_with_index do |notification, index|
        if queue(notification, delay_seconds: batch_delay(index))
          queued_count += 1
        else
          skipped_count += 1
        end
      end

      expired_count = NotificationRepository
        .expired_waiting_for_credit_for_business(
          @business,
          max_age_seconds: @business.credit_waiting_max_age_seconds,
        )
        .count
    end

    Result.new(
      queued_count:,
      skipped_count:,
      remaining_count: waiting_count,
      expired_count:,
    )
  end

  private

  def empty_result(skipped_count: 0)
    Result.new(queued_count: 0, skipped_count:, remaining_count: waiting_count, expired_count: expired_count)
  end

  def queue(notification, delay_seconds:)
    queued = false

    NotificationRepository.transaction do
      NotificationRepository.with_lock(business: @business, notification:) do
        notification.reload
        next unless waiting_for_credit?(notification)
        next if notification.sms_enqueued_at.present?

        NotificationRepository.update!(
          business: @business,
          notification:,
          attributes: {
            failure_reason: nil,
            sms_enqueued_at: Time.current,
            sms_job_id: nil,
          },
        )

        job_id = if delay_seconds.to_i.positive?
          SendSmsJob.perform_in(delay_seconds, notification.business_id, notification.id)
        else
          SendSmsJob.perform_async(notification.business_id, notification.id)
        end

        NotificationRepository.update!(
          business: @business,
          notification:,
          attributes: { sms_job_id: job_id },
        )
        queued = true
      end
    end

    queued
  end

  def eligible?(notification)
    return false unless waiting_for_credit?(notification)
    return false if notification.sms_enqueued_at.present?

    notification.created_at >= max_age_cutoff
  end

  def waiting_for_credit?(notification)
    notification.waiting_for_credit?
  end

  def waiting_count
    NotificationRepository.waiting_for_credit_for_business(@business)
      .where(sms_enqueued_at: nil)
      .count
  end

  def expired_count
    NotificationRepository.expired_waiting_for_credit_for_business(
      @business,
      max_age_seconds: @business.credit_waiting_max_age_seconds,
    ).count
  end

  def max_age_cutoff
    Time.current - @business.credit_waiting_max_age_seconds.to_i.seconds
  end

  def queue_capacity
    available_credits = @business.demo_credits.to_i
    prepaid_waiting = NotificationRepository
      .eligible_waiting_for_credit_for_business(
        @business,
        max_age_seconds: @business.credit_waiting_max_age_seconds,
      )
      .where.not(credit_consumed_at: nil)
      .count
    queued_jobs_requiring_credit = NotificationRepository.for_business(@business)
      .where(status: [ Notification.statuses.fetch("pending"), Notification.statuses.fetch("waiting_for_credit") ])
      .where.not(sms_enqueued_at: nil)
      .where(credit_consumed_at: nil)
      .count

    [ available_credits + prepaid_waiting - queued_jobs_requiring_credit, 0 ].max
  end

  def batch_delay(index)
    (index / Sms::Provider::BATCH_SIZE) * Sms::Provider::BATCH_DELAY_SECONDS
  end
end
