class SmsTemplate < ApplicationRecord
  AMOUNT_PLACEHOLDER = "{tutar}"
  DEFAULT_PAYMENT_SUCCEEDED_BODY = "Ödemeniz alındı: #{AMOUNT_PLACEHOLDER}"

  belongs_to :business

  enum :event_type, { payment_succeeded: 0 }

  validates :event_type, presence: true, uniqueness: { scope: :business_id }
  validates :body, presence: true
  validates :active, inclusion: { in: [ true, false ] }
  validate :body_includes_amount_placeholder

  private

  def body_includes_amount_placeholder
    return if body.to_s.include?(AMOUNT_PLACEHOLDER)

    errors.add(:body, :invalid)
  end
end
