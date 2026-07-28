module Sms
  module Provider
    DEFAULT_TIMEOUT_SECONDS = 5
    RETRY_COUNT = 5
    QUEUE = "default"
    IDEMPOTENCY_KEY_PREFIX = "notification:"
    SEND_LOCK_KEY_PREFIX = "sms_send_lock:notification:"
    IDEMPOTENCY_TTL_SECONDS = 30.days.to_i
    MOCK_IDEMPOTENCY_KEY_PREFIX = "mock_sms:idempotency:"
    BATCH_SIZE = 50
    BATCH_DELAY_SECONDS = 10
    SWEEP_INTERVAL_SECONDS = 60
    ORPHAN_JOB_GRACE_SECONDS = 5.minutes.to_i
    SWEEP_LOCK_KEY = "sms_credit_retry:sweep_lock"
    SWEEP_SCHEDULE_KEY = "sms_credit_retry:sweep_schedule"
    SEND_LOCK_UNAVAILABLE = "sms_send_lock_unavailable"
  end
end
