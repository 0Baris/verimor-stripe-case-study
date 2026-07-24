class StripeWebhookDelivery < ApplicationRecord
  enum :status, {
    received: "received",
    verified: "verified",
    processed: "processed",
    ignored: "ignored",
    duplicate: "duplicate",
    rejected: "rejected",
    failed: "failed"
  }, default: :received

  validates :raw_payload, presence: true
end
