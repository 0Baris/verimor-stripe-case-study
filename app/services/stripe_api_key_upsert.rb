class StripeApiKeyUpsert
  Result = Data.define(:connection)

  def self.call(business:, api_key:)
    new(business:, api_key:).call
  end

  def initialize(business:, api_key:)
    @business = business
    @api_key = api_key
  end

  def call
    raise StripeIntegration::Errors.api_key_required if @api_key.to_s.strip.blank?

    result = StripeCredentialUpdate.call(
      business: @business,
      api_key: @api_key,
    )
    Result.new(connection: result.connection)
  end
end
