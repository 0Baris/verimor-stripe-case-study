module StripeIntegration
  module Errors
    Definition = Data.define(:code, :status, :message_template)

    INVALID_CHECKOUT_AMOUNT = Definition.new(
      ErrorCode::INVALID_CHECKOUT_AMOUNT,
      :unprocessable_content,
      "The submitted data is invalid"
    )
    CHECKOUT_AMOUNT_BELOW_MINIMUM = Definition.new(
      ErrorCode::CHECKOUT_AMOUNT_BELOW_MINIMUM,
      :unprocessable_content,
      "The Checkout amount is below the permitted minimum"
    )
    ACCOUNT_NOT_CONNECTED = Definition.new(
      ErrorCode::ACCOUNT_NOT_CONNECTED,
      :unprocessable_content,
      "Connect a Stripe account before creating a Checkout Session"
    )
    CHECKOUT_FAILED = Definition.new(ErrorCode::CHECKOUT_FAILED, :unprocessable_content, "Stripe could not create the Checkout Session")
    CONNECT_STATE_INVALID = Definition.new(ErrorCode::CONNECT_STATE_INVALID, :unauthorized, "The Stripe Connect state is invalid or expired")
    ACCOUNT_ALREADY_CONNECTED = Definition.new(
      ErrorCode::ACCOUNT_ALREADY_CONNECTED,
      :unprocessable_content,
      "This Stripe account is already connected to another business"
    )
    CONNECTION_FAILED = Definition.new(ErrorCode::CONNECTION_FAILED, :unprocessable_content, "Stripe could not complete the connection")
    INVALID_WEBHOOK_SIGNATURE = Definition.new(ErrorCode::INVALID_WEBHOOK_SIGNATURE, :bad_request, "The Stripe webhook signature is invalid")
    UNKNOWN_WEBHOOK_BUSINESS = Definition.new(ErrorCode::UNKNOWN_WEBHOOK_BUSINESS, :bad_request, "The webhook business could not be resolved")
    WEBHOOK_PAYMENT_CONFLICT = Definition.new(
      ErrorCode::WEBHOOK_PAYMENT_CONFLICT,
      :conflict,
      "The payment is already associated with another business"
    )

    def self.invalid_checkout_amount(details: nil) = exception(INVALID_CHECKOUT_AMOUNT, details:)
    def self.checkout_amount_below_minimum(details: nil) = exception(CHECKOUT_AMOUNT_BELOW_MINIMUM, details:)
    def self.account_not_connected(details: nil) = exception(ACCOUNT_NOT_CONNECTED, details:)
    def self.checkout_failed(details: nil) = exception(CHECKOUT_FAILED, details:)
    def self.connect_state_invalid(details: nil) = exception(CONNECT_STATE_INVALID, details:)
    def self.account_already_connected(details: nil) = exception(ACCOUNT_ALREADY_CONNECTED, details:)
    def self.connection_failed(details: nil) = exception(CONNECTION_FAILED, details:)
    def self.invalid_webhook_signature(details: nil) = exception(INVALID_WEBHOOK_SIGNATURE, details:)
    def self.unknown_webhook_business(details: nil) = exception(UNKNOWN_WEBHOOK_BUSINESS, details:)
    def self.webhook_payment_conflict(details: nil) = exception(WEBHOOK_PAYMENT_CONFLICT, details:)

    def self.exception(definition, details:)
      DomainException.new(code: definition.code, status: definition.status, message: definition.message_template, details:)
    end
    private_class_method :exception
  end
end

module Stripe
  Errors = StripeIntegration::Errors unless const_defined?(:Errors, false)
end
