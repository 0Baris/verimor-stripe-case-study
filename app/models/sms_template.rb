class SmsTemplate < ApplicationRecord
  # Compatibility aliases; the source of truth lives in Sms::Template.
  AMOUNT_PLACEHOLDER = Sms::Template::AMOUNT_PLACEHOLDER
  EVENT_TYPES = Sms::Template::EVENT_TYPES
  DEFAULT_BODIES = Sms::Template::DEFAULT_BODIES
  EVENT_DESCRIPTIONS = Sms::Template::EVENT_DESCRIPTIONS
  DEFAULT_PAYMENT_SUCCEEDED_BODY = Sms::Template::DEFAULT_BODIES.fetch(:payment_succeeded)

  belongs_to :business

  enum :event_type, Sms::Template::EVENT_TYPES

  validates :event_type, presence: true, uniqueness: { scope: :business_id }
  validates :body, presence: true
  validates :active, inclusion: { in: [ true, false ] }
  validate :body_includes_amount_placeholder

  def self.default_body_for(event_type)
    Sms::Template::DEFAULT_BODIES.fetch(event_type.to_sym)
  end

  def self.description_for(event_type)
    Sms::Template::EVENT_DESCRIPTIONS.fetch(event_type.to_sym)
  end

  private

  def body_includes_amount_placeholder
    return if body.to_s.include?(Sms::Template::AMOUNT_PLACEHOLDER)

    errors.add(:body, :invalid)
  end
end
