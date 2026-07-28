class Notification < ApplicationRecord
  belongs_to :business

  before_validation :ensure_event_identity, on: :create

  enum :status, {
    pending: Notifications::Status::PENDING,
    sent: Notifications::Status::SENT,
    failed: Notifications::Status::FAILED,
    waiting_for_credit: Notifications::Status::WAITING_FOR_CREDIT,
  }, default: :pending

  validates :stripe_event_id, presence: true
  validates :stripe_event_type, presence: true
  validates :stripe_resource_id, presence: true
  # The database unique index is the source of truth for webhook idempotency.
  # Application-level uniqueness validation is race-prone and would turn a
  # normal duplicate webhook into RecordInvalid instead of our accepted reply.
  validates :stripe_payment_intent_id, presence: true

  validates :customer_phone, presence: true, unless: :pending?
  validates :amount_cents, numericality: { greater_than: 0 }, unless: :pending?
  validates :message_body, presence: true, unless: :pending?

  private

  def ensure_event_identity
    self.stripe_event_type ||= Stripe::EventType::CHECKOUT_SESSION_COMPLETED
    self.stripe_resource_id ||= stripe_payment_intent_id
  end
end
