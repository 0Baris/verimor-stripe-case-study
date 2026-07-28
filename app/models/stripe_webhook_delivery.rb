class StripeWebhookDelivery < ApplicationRecord
  belongs_to :business

  enum :status, Notifications::WebhookDeliveryStatus::ALL, default: :received

  validates :raw_payload, presence: true
end
