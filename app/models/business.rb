class Business < ApplicationRecord
  has_one :oauth_application,
    class_name: "Doorkeeper::Application",
    dependent: :destroy,
    inverse_of: :business
  has_one :stripe_connection, dependent: :destroy
  has_many :notifications, dependent: :destroy
  has_many :sms_templates, dependent: :destroy

  enum :stripe_connection_type, { oauth: 0, api_key: 1 }, default: :oauth

  before_validation :ensure_public_id, on: :create
  after_create :create_default_sms_template!

  validates :name, presence: true
  validates :public_id, presence: true, uniqueness: true
  validates :stripe_account_id, uniqueness: true, allow_nil: true

  private

  def ensure_public_id
    self.public_id ||= SecureRandom.uuid
  end

  def create_default_sms_template!
    sms_templates.create!(
      event_type: :payment_succeeded,
      body: SmsTemplate::DEFAULT_PAYMENT_SUCCEEDED_BODY,
      active: true,
    )
  end
end
