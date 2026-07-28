class StripeAppLinker
  def self.call(account_id:, link_code:, livemode: false)
    new(account_id:, link_code:, livemode:).call
  end

  def initialize(account_id:, link_code:, livemode:)
    @account_id = account_id.to_s
    @link_code = link_code.to_s
    @livemode = ActiveModel::Type::Boolean.new.cast(livemode)
  end

  def call
    raise StripeIntegration::Errors.app_link_code_invalid if @account_id.blank? || @link_code !~ Stripe::LinkCode::FORMAT

    StripeAppLinkCodeRepository.transaction do
      link = StripeAppLinkCodeRepository.lock_by_digest(StripeAppLinkCode.digest(@link_code))
      raise StripeIntegration::Errors.app_link_code_invalid unless link
      raise StripeIntegration::Errors.app_link_code_invalid if link.used_at.present?
      raise StripeIntegration::Errors.app_link_code_expired if link.expires_at.past?

      existing = StripeConnectionRepository.find_by_account_id(@account_id)
      if existing && existing.business_id != link.business_id
        raise StripeIntegration::Errors.account_already_connected
      end

      connection = StripeConnectionRepository.for_business(link.business) ||
        StripeConnectionRepository.build_for_business(link.business)
      account_changed = connection.stripe_account_id.present? && connection.stripe_account_id != @account_id
      connection_attributes = {
        stripe_account_id: @account_id,
        scope: Stripe::Credential::RESTRICTED_API_KEY_SCOPE,
        livemode: @livemode,
        installed_at: Time.current,
        uninstalled_at: nil,
      }
      if account_changed
        connection_attributes.merge!(
          api_key: nil,
          webhook_signing_secret: nil,
          webhook_public_id: SecureRandom.hex(24),
        )
      end
      StripeConnectionRepository.update!(
        business: link.business,
        connection:,
        attributes: connection_attributes,
      )
      StripeAppLinkCodeRepository.mark_used!(business: link.business, link:)
      connection
    rescue ActiveRecord::RecordInvalid => error
      raise StripeIntegration::Errors.account_already_connected if error.record.errors.of_kind?(:stripe_account_id, :taken)

      raise
    end
  end
end
