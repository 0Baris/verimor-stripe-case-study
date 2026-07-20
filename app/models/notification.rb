class Notification < ApplicationRecord
  belongs_to :business

  enum :status, { pending: 0, sent: 1, failed: 2 }

  validates :stripe_event_id, presence: true, uniqueness: { scope: :business_id }

  validates :customer_phone, presence: true, unless: :pending?
  validates :amount_cents, numericality: { greater_than: 0 }, allow_nil: true, unless: :pending?
  validates :message_body, presence: true, unless: :pending?
end
