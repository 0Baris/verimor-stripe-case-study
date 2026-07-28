class NotificationRepository
  class << self
    def for_business(business)
      Notification.where(business_id: business.id)
    end

    def ordered_for_business(business)
      for_business(business).order(created_at: :desc)
    end

    def waiting_for_credit_for_business(business)
      for_business(business)
        .where(status: Notifications::Status::WAITING_FOR_CREDIT)
        .order(created_at: :asc)
    end

    def eligible_waiting_for_credit_for_business(business, max_age_seconds:)
      cutoff = Time.current - max_age_seconds.to_i.seconds
      waiting_for_credit_for_business(business)
        .where("created_at >= ?", cutoff)
        .where(sms_enqueued_at: nil)
        .reorder(Arel.sql("credit_consumed_at IS NULL ASC"), created_at: :asc)
    end

    def expired_waiting_for_credit_for_business(business, max_age_seconds:)
      cutoff = Time.current - max_age_seconds.to_i.seconds
      waiting_for_credit_for_business(business).where("created_at < ?", cutoff)
    end

    def queued_waiting_for_credit_for_business(business)
      waiting_for_credit_for_business(business).where.not(sms_enqueued_at: nil)
    end

    def reconcile_unstarted_pending_for_credit!(business)
      moved = reconcile_orphaned_pending_for_credit!(business)
      BusinessRepository.with_lock(business) do
        business.reload
        next if business.demo_credits.to_i.positive?

        moved += for_business(business)
          .where(
            status: Notification.statuses.fetch("pending"),
            attempts: 0,
            credit_consumed_at: nil,
            sms_enqueued_at: nil,
            sms_job_id: nil,
          )
          .update_all(
            status: Notifications::Status::WAITING_FOR_CREDIT,
            failure_reason: Notifications::DemoCredit::INSUFFICIENT_REASON,
            sms_enqueued_at: nil,
            sms_job_id: nil,
            updated_at: Time.current,
          )
      end
      moved
    end

    def reconcile_orphaned_pending_for_credit!(business, grace_seconds: Sms::Provider::ORPHAN_JOB_GRACE_SECONDS)
      cutoff = Time.current - grace_seconds.to_i.seconds
      pending_status = Notification.statuses.fetch("pending")
      waiting_status = Notification.statuses.fetch("waiting_for_credit")
      moved = 0

      candidates = for_business(business)
        .where(status: [ pending_status, waiting_status ])
        .where.not(sms_enqueued_at: nil)
        .where("updated_at < ?", cutoff)
        .to_a
      present_job_ids = SmsJobPresence.present_ids(candidates.map(&:sms_job_id))

      candidates.each do |notification|
          with_lock(business:, notification:) do
            notification.reload
            next unless notification.status_before_type_cast.in?([ pending_status, waiting_status ])
            next if notification.sms_enqueued_at.blank? || notification.updated_at >= cutoff
            next if present_job_ids.include?(notification.sms_job_id)

            update!(
              business:,
              notification:,
              attributes: {
                status: :waiting_for_credit,
                failure_reason: Notifications::ProcessingReason::SMS_JOB_ORPHANED,
                sms_enqueued_at: nil,
                sms_job_id: nil,
              },
            )
            moved += 1
          end
        end

      moved
    end

    def find_for_business!(business, id)
      for_business(business).find(id)
    end

    def find_for_business(business, id)
      for_business(business).find_by(id:)
    end

    def create!(business:, attributes: {})
      for_business(business).create!(attributes.merge(business_id: business.id))
    end

    def update!(business:, notification:, attributes: {})
      ensure_business_scope!(notification, business)
      notification.update!(attributes.merge(business_id: business.id))
      notification
    end

    def increment_attempts!(business:, notification:)
      ensure_business_scope!(notification, business)
      notification.increment!(:attempts)
      notification
    end

    def destroy!(business:, notification:)
      ensure_business_scope!(notification, business)
      notification.destroy!
    end

    def with_lock(business:, notification:, &block)
      ensure_business_scope!(notification, business)
      notification.with_lock(&block)
    end

    def find_duplicate(business:, event_type:, resource_id:, event_id: nil)
      for_business(business).find_by(
        stripe_event_type: event_type,
        stripe_resource_id: resource_id,
      ) || (event_id && for_business(business).find_by(
        stripe_event_id: event_id,
        stripe_event_type: event_type,
      ))
    end

    def payment_phone(business:, payment_intent_id:)
      return if payment_intent_id.blank?

      for_business(business)
        .where(stripe_payment_intent_id: payment_intent_id)
        .where.not(customer_phone: [ nil, "" ])
        .order(created_at: :desc)
        .pick(:customer_phone)
    end

    def filter(scope, phone: nil, payment_id: nil, event_id: nil)
      if phone.present?
        digits = phone.to_s.gsub(/\D/, "")
        return scope.none if digits.blank?

        scope = scope.where(
          "regexp_replace(customer_phone, '[^0-9]', '', 'g') LIKE ?",
          "%#{digits}%",
        )
      end
      scope = scope.where("stripe_payment_intent_id LIKE ?", "%#{payment_id}%") if payment_id.present?
      scope = scope.where("stripe_event_id LIKE ?", "%#{event_id}%") if event_id.present?
      scope
    end

    def transaction(&block)
      Notification.transaction(&block)
    end

    private

    def ensure_business_scope!(notification, business)
      raise ActiveRecord::RecordNotFound unless business && notification.business_id == business.id
    end
  end
end
