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
    ACCOUNT_ALREADY_CONNECTED = Definition.new(
      ErrorCode::ACCOUNT_ALREADY_CONNECTED,
      :unprocessable_content,
      "This Stripe account is already connected to another business"
    )
    APP_INSTALLATION_NOT_FOUND = Definition.new(ErrorCode::APP_INSTALLATION_NOT_FOUND, :not_found, "No Stripe App installation was found for this business")
    APP_LINK_CODE_INVALID = Definition.new(ErrorCode::APP_LINK_CODE_INVALID, :bad_request, "The Stripe App link code is invalid")
    APP_LINK_CODE_EXPIRED = Definition.new(ErrorCode::APP_LINK_CODE_EXPIRED, :unprocessable_content, "The Stripe App link code has expired")
    UNKNOWN_ACCOUNT = Definition.new(ErrorCode::UNKNOWN_ACCOUNT, :bad_request, "The Stripe account could not be resolved")
    APP_SIGNATURE_INVALID = Definition.new(ErrorCode::APP_SIGNATURE_INVALID, :bad_request, "The Stripe App request signature is invalid")
    INVALID_WEBHOOK_SIGNATURE = Definition.new(ErrorCode::INVALID_WEBHOOK_SIGNATURE, :bad_request, "The Stripe webhook signature is invalid")
    UNKNOWN_WEBHOOK_BUSINESS = Definition.new(ErrorCode::UNKNOWN_WEBHOOK_BUSINESS, :bad_request, "The webhook business could not be resolved")
    WEBHOOK_ACCOUNT_MISMATCH = Definition.new(ErrorCode::WEBHOOK_ACCOUNT_MISMATCH, :bad_request, "The webhook account does not match the configured Stripe account")
    WEBHOOK_SECRET_NOT_CONFIGURED = Definition.new(ErrorCode::WEBHOOK_SECRET_NOT_CONFIGURED, :unprocessable_content, "Configure a signing secret for this Stripe webhook endpoint")
    WEBHOOK_SECRET_INVALID = Definition.new(ErrorCode::WEBHOOK_SECRET_INVALID, :unprocessable_content, "The Stripe webhook signing secret is invalid")
    WEBHOOK_PAYLOAD_TOO_LARGE = Definition.new(
      ErrorCode::WEBHOOK_PAYLOAD_TOO_LARGE,
      :content_too_large,
      "The Stripe webhook payload is too large",
    )
    WEBHOOK_PAYMENT_CONFLICT = Definition.new(
      ErrorCode::WEBHOOK_PAYMENT_CONFLICT,
      :conflict,
      "The payment is already associated with another business"
    )
    API_KEY_REQUIRED = Definition.new(ErrorCode::API_KEY_REQUIRED, :unprocessable_content, "A Stripe Restricted API Key is required")
    API_KEY_INVALID = Definition.new(ErrorCode::API_KEY_INVALID, :unprocessable_content, "The Stripe API Key is invalid")
    API_KEY_ACCOUNT_MISMATCH = Definition.new(ErrorCode::API_KEY_ACCOUNT_MISMATCH, :unprocessable_content, "The Stripe API Key belongs to a different account")
    API_KEY_PERMISSION_DENIED = Definition.new(ErrorCode::API_KEY_PERMISSION_DENIED, :unprocessable_content, "The Stripe API Key does not have the required permissions")
    API_KEY_NOT_CONFIGURED = Definition.new(ErrorCode::API_KEY_NOT_CONFIGURED, :unprocessable_content, "Configure a Stripe Restricted API Key before creating a Checkout Session")

    def self.invalid_checkout_amount(details: nil) = exception(INVALID_CHECKOUT_AMOUNT, details:)
    def self.checkout_amount_below_minimum(details: nil) = exception(CHECKOUT_AMOUNT_BELOW_MINIMUM, details:)
    def self.account_not_connected(details: nil) = exception(ACCOUNT_NOT_CONNECTED, details:)
    def self.checkout_failed(details: nil) = exception(CHECKOUT_FAILED, details:)
    def self.account_already_connected(details: nil) = exception(ACCOUNT_ALREADY_CONNECTED, details:)
    def self.app_installation_not_found(details: nil) = exception(APP_INSTALLATION_NOT_FOUND, details:)
    def self.app_link_code_invalid(details: nil) = exception(APP_LINK_CODE_INVALID, details:)
    def self.app_link_code_expired(details: nil) = exception(APP_LINK_CODE_EXPIRED, details:)
    def self.unknown_account(details: nil) = exception(UNKNOWN_ACCOUNT, details:)
    def self.app_signature_invalid(details: nil) = exception(APP_SIGNATURE_INVALID, details:)
    def self.invalid_webhook_signature(details: nil) = exception(INVALID_WEBHOOK_SIGNATURE, details:)
    def self.unknown_webhook_business(details: nil) = exception(UNKNOWN_WEBHOOK_BUSINESS, details:)
    def self.webhook_account_mismatch(details: nil) = exception(WEBHOOK_ACCOUNT_MISMATCH, details:)
    def self.webhook_secret_not_configured(details: nil) = exception(WEBHOOK_SECRET_NOT_CONFIGURED, details:)
    def self.webhook_secret_invalid(details: nil) = exception(WEBHOOK_SECRET_INVALID, details:)
    def self.webhook_payload_too_large(details: nil) = exception(WEBHOOK_PAYLOAD_TOO_LARGE, details:)
    def self.webhook_payment_conflict(details: nil) = exception(WEBHOOK_PAYMENT_CONFLICT, details:)
    def self.api_key_required(details: nil) = exception(API_KEY_REQUIRED, details:)
    def self.api_key_invalid(details: nil) = exception(API_KEY_INVALID, details:)
    def self.api_key_account_mismatch(details: nil) = exception(API_KEY_ACCOUNT_MISMATCH, details:)
    def self.api_key_permission_denied(details: nil) = exception(API_KEY_PERMISSION_DENIED, details:)
    def self.api_key_not_configured(details: nil) = exception(API_KEY_NOT_CONFIGURED, details:)

    def self.exception(definition, details:)
      DomainException.new(code: definition.code, status: definition.status, message: definition.message_template, details:)
    end
    private_class_method :exception
  end
end

module Stripe
  Errors = StripeIntegration::Errors unless const_defined?(:Errors, false)
end
