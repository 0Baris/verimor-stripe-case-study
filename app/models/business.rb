class Business < ApplicationRecord
  has_secure_password

  has_one :stripe_connection, dependent: :destroy
  has_many :stripe_app_link_codes, dependent: :destroy
  has_many :notifications, dependent: :destroy
  has_many :sms_templates, dependent: :destroy
  has_many :stripe_webhook_deliveries, dependent: :destroy

  before_validation :ensure_public_id, on: :create
  after_create :create_default_sms_template!

  validates :name, presence: true
  validates :public_id, presence: true, uniqueness: true
  validates :email, presence: true, uniqueness: { case_sensitive: false }
  validates :password, length: { minimum: 8 }, allow_nil: true
  validates :demo_credits, numericality: { greater_than_or_equal_to: 0 }
  validates :auto_send_credit_waiting_sms, inclusion: { in: [ true, false ] }
  validates :credit_waiting_max_age_seconds, inclusion: { in: Notifications::CreditWaiting::MAX_AGE_OPTIONS.values }

  def add_demo_credits!(amount = Notifications::DemoCredit::DEFAULT_AMOUNT)
    BusinessRepository.add_demo_credits!(self, amount)
  end

  def reset_demo_credits!
    BusinessRepository.reset_demo_credits!(self)
  end

  before_validation :ensure_legacy_credentials, on: :create

  private

  def ensure_public_id
    self.public_id ||= SecureRandom.uuid
  end

  def ensure_legacy_credentials
    self.email ||= "legacy-#{public_id || SecureRandom.uuid}@invalid.local"
    self.password_digest ||= BCrypt::Password.create(SecureRandom.hex(32))
  end

  def create_default_sms_template!
    Sms::Template::EVENT_TYPES.each_key do |event_type|
      SmsTemplateRepository.create!(
        business: self,
        attributes: {
          event_type:,
          body: SmsTemplate.default_body_for(event_type),
          active: true,
        },
      )
    end
  end
end
