class StripeConnection < ApplicationRecord
  belongs_to :business

  encrypts :api_key
  encrypts :webhook_signing_secret

  before_validation :ensure_installed_at, on: :create
  before_validation :ensure_webhook_public_id, on: :create

  validates :stripe_account_id, presence: true, uniqueness: true

  scope :active, -> { where(uninstalled_at: nil) }

  def active?
    uninstalled_at.nil?
  end

  def credentialed?
    api_key.present?
  end

  def webhook_configured?
    webhook_signing_secret.present?
  end

  def webhook_path
    "/api/v1/stripe/webhooks/#{webhook_public_id}"
  end

  private

  def ensure_installed_at
    self.installed_at ||= Time.current
  end

  def ensure_webhook_public_id
    self.webhook_public_id ||= SecureRandom.hex(24)
  end
end
