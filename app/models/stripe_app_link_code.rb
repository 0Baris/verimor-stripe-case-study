class StripeAppLinkCode < ApplicationRecord
  TTL = Stripe::LinkCode::TTL

  belongs_to :business

  validates :token_digest, :expires_at, presence: true

  scope :usable, -> { where(used_at: nil).where("expires_at > ?", Time.current) }

  def self.issue_for(business)
    StripeAppLinkCodeRepository.issue_for(business)
  end

  def self.digest(raw_code)
    OpenSSL::HMAC.hexdigest(
      "SHA256",
      Rails.application.key_generator.generate_key("stripe-app-link-code", 32),
      raw_code.to_s,
    )
  end

  def usable?
    used_at.nil? && expires_at.future?
  end
end
