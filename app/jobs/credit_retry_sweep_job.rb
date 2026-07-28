class CreditRetrySweepJob
  include Sidekiq::Job

  LOCK_RELEASE_SCRIPT = <<~LUA.freeze
    if redis.call("GET", KEYS[1]) == ARGV[1] then
      return redis.call("DEL", KEYS[1])
    end
    return 0
  LUA

  sidekiq_options retry: 3, queue: Sms::Provider::QUEUE

  def self.ensure_scheduled
    scheduled = Sidekiq.redis do |redis|
      redis.set(
        Sms::Provider::SWEEP_SCHEDULE_KEY,
        "1",
        "nx",
        "ex",
        Sms::Provider::SWEEP_INTERVAL_SECONDS + 30,
      )
    end
    perform_in(Sms::Provider::SWEEP_INTERVAL_SECONDS) if scheduled
  end

  def perform
    lock_token = SecureRandom.hex(16)
    lock_acquired = Sidekiq.redis do |redis|
      redis.set(
        Sms::Provider::SWEEP_LOCK_KEY,
        lock_token,
        "nx",
        "ex",
        Sms::Provider::SWEEP_INTERVAL_SECONDS - 1,
      )
    end
    unless lock_acquired
      self.class.ensure_scheduled
      return
    end

    BusinessRepository.credit_reconciliation_candidates.find_each do |business|
      NotificationRepository.reconcile_unstarted_pending_for_credit!(business)
    end

    BusinessRepository.auto_credit_retry_candidates.find_each do |business|
      NotificationCreditRetry.call_all(business:, automatic: true)
    end
  ensure
    if lock_acquired
      Sidekiq.redis do |redis|
        redis.call("EVAL", LOCK_RELEASE_SCRIPT, 1, Sms::Provider::SWEEP_LOCK_KEY, lock_token)
      end
      Sidekiq.redis { |redis| redis.del(Sms::Provider::SWEEP_SCHEDULE_KEY) }
      self.class.ensure_scheduled
    end
  end
end
