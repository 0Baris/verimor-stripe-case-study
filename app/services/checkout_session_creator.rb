class CheckoutSessionCreator
  MINIMUM_AMOUNT_CENTS = StripeIntegration::Checkout::MINIMUM_AMOUNT_CENTS

  Result = Struct.new(:session, :success?, keyword_init: true)

  def self.call(business:, amount_cents:)
    new(business:, amount_cents:).call
  end

  def initialize(business:, amount_cents:)
    @business = business
    @amount_cents = amount_cents.to_i
  end

  def call
    raise StripeIntegration::Errors.invalid_checkout_amount unless @amount_cents.positive?
    raise StripeIntegration::Errors.checkout_amount_below_minimum(
      details: { minimum_amount_cents: StripeIntegration::Checkout::MINIMUM_AMOUNT_CENTS },
    ) if @amount_cents < StripeIntegration::Checkout::MINIMUM_AMOUNT_CENTS
    raise StripeIntegration::Errors.account_not_connected unless connection
    raise StripeIntegration::Errors.api_key_not_configured unless connection.api_key.present?

    session = Stripe::Checkout::Session.create(
      {
        mode: "payment",
        line_items: [
          {
            price_data: {
              currency: StripeIntegration::Checkout::DEFAULT_CURRENCY,
              product_data: { name: StripeIntegration::Checkout::DEFAULT_PRODUCT_NAME },
              unit_amount: @amount_cents
            },
            quantity: 1
          }
        ],
        phone_number_collection: { enabled: true },
        metadata: { business_id: @business.public_id },
        payment_intent_data: { metadata: { business_id: @business.public_id } },
        success_url: ENV.fetch("CHECKOUT_SUCCESS_URL", "#{StripeIntegration::Checkout::DEFAULT_BASE_URL}#{StripeIntegration::Checkout::SUCCESS_PATH}"),
        cancel_url: ENV.fetch("CHECKOUT_CANCEL_URL", "#{StripeIntegration::Checkout::DEFAULT_BASE_URL}#{StripeIntegration::Checkout::CANCEL_PATH}")
      },
      {
        api_key: connection.api_key,
      },
    )

    Result.new(session:, success?: true)
  rescue Stripe::StripeError => e
    Rails.logger.warn(
      "stripe_checkout_failed class=#{e.class.name} code=#{stripe_error_code(e)} " \
      "http_status=#{stripe_http_status(e)} request_id=#{stripe_request_id(e)} message=#{e.message.inspect}",
    )
    raise StripeIntegration::Errors.checkout_failed
  end

  private

  def connection
    @connection ||= StripeConnectionRepository.active_for_business(@business)
  end

  def stripe_error_code(error)
    error.respond_to?(:code) ? error.code : nil
  end

  def stripe_request_id(error)
    error.respond_to?(:request_id) ? error.request_id : nil
  end

  def stripe_http_status(error)
    error.respond_to?(:http_status) ? error.http_status : nil
  end
end
