class StripeCredentialUpdate
  Result = Data.define(:connection)

  def self.call(business:, api_key: nil, webhook_signing_secret: nil)
    new(business:, api_key:, webhook_signing_secret:).call
  end

  def initialize(business:, api_key:, webhook_signing_secret:)
    @business = business
    @api_key = api_key.to_s.strip
    @webhook_signing_secret = webhook_signing_secret.to_s.strip
  end

  def call
    connection = StripeConnectionRepository.active_for_business(@business)
    raise StripeIntegration::Errors.account_not_connected unless connection

    attributes = {}
    if @api_key.present?
      StripeCredentialVerifier.call(
        api_key: @api_key,
        stripe_account_id: connection.stripe_account_id,
      )
      attributes.merge!(
        api_key: @api_key,
        scope: Stripe::Credential::RESTRICTED_API_KEY_SCOPE,
        livemode: @api_key.start_with?("rk_live_"),
      )
    end

    if @webhook_signing_secret.present?
      raise StripeIntegration::Errors.webhook_secret_invalid unless @webhook_signing_secret.match?(Stripe::Credential::WEBHOOK_SECRET_PATTERN)

      attributes[:webhook_signing_secret] = @webhook_signing_secret
    end

    return Result.new(connection:) if attributes.empty?

    ActiveRecord::Base.transaction do
      StripeConnectionRepository.update!(business: @business, connection:, attributes:)
    end

    Result.new(connection:)
  end
end
