module Notifications
  module WebhookDeliveryStatus
    RECEIVED = "received"
    VERIFIED = "verified"
    PROCESSED = "processed"
    IGNORED = "ignored"
    DUPLICATE = "duplicate"
    REJECTED = "rejected"
    FAILED = "failed"

    ALL = {
      received: RECEIVED,
      verified: VERIFIED,
      processed: PROCESSED,
      ignored: IGNORED,
      duplicate: DUPLICATE,
      rejected: REJECTED,
      failed: FAILED,
    }.freeze
  end
end
