class BusinessRepository
  class << self
    def all
      Business.all
    end

    def find(id)
      Business.find(id)
    end

    def find_by_id(id)
      Business.find_by(id:)
    end

    def find_by_public_id(public_id)
      Business.find_by(public_id:)
    end

    def find_by_email(email)
      Business.where("LOWER(email) = ?", email.to_s.strip.downcase).first
    end

    def create!(attributes = {})
      Business.create!(attributes)
    end

    def update!(business, attributes = {})
      business.update!(attributes)
      business
    end

    def destroy!(business)
      business.destroy!
    end

    def with_lock(business, &block)
      business.with_lock(&block)
    end

    def add_demo_credits!(business, amount = Notifications::DemoCredit::DEFAULT_AMOUNT)
      raise ArgumentError, "amount must be positive" unless amount.to_i.positive?

      with_lock(business) do
        update!(business, demo_credits: business.demo_credits.to_i + amount.to_i)
      end
    end

    def reset_demo_credits!(business)
      with_lock(business) do
        update!(business, demo_credits: 0)
      end
    end

    # Decrements one credit while holding the business row lock. The caller
    # can wrap this in a larger transaction together with Notification.
    def reserve_demo_credit!(business)
      with_lock(business) do
        next false if business.demo_credits.to_i <= 0

        update!(business, demo_credits: business.demo_credits.to_i - 1)
        true
      end
    end

    def auto_credit_retry_candidates
      Business
        .joins(:notifications)
        .where(auto_send_credit_waiting_sms: true)
        .where(
          <<~SQL.squish,
            (
              notifications.status = :waiting_status
              AND (
                businesses.demo_credits > 0
                OR notifications.credit_consumed_at IS NOT NULL
              )
            ) OR (
              notifications.status = :pending_status
              AND notifications.sms_enqueued_at IS NOT NULL
              AND notifications.updated_at < :orphan_cutoff
            )
          SQL
          waiting_status: Notification.statuses.fetch("waiting_for_credit"),
          pending_status: Notification.statuses.fetch("pending"),
          orphan_cutoff: Time.current - Sms::Provider::ORPHAN_JOB_GRACE_SECONDS,
        )
        .distinct
    end

    def credit_reconciliation_candidates
      Business
        .joins(:notifications)
        .where(
          <<~SQL.squish,
            (
              notifications.status IN (:reconcilable_statuses)
              AND notifications.sms_enqueued_at IS NOT NULL
              AND notifications.updated_at < :orphan_cutoff
            ) OR (
              notifications.status = :pending_status
              AND notifications.attempts = 0
              AND notifications.credit_consumed_at IS NULL
              AND notifications.sms_enqueued_at IS NULL
              AND notifications.sms_job_id IS NULL
              AND businesses.demo_credits <= 0
            )
          SQL
          reconcilable_statuses: [
            Notification.statuses.fetch("pending"),
            Notification.statuses.fetch("waiting_for_credit"),
          ],
          pending_status: Notification.statuses.fetch("pending"),
          orphan_cutoff: Time.current - Sms::Provider::ORPHAN_JOB_GRACE_SECONDS,
        )
        .distinct
    end
  end
end
