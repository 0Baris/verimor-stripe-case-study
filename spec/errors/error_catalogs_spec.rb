# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Error catalogs" do
  it "defines a code, HTTP status, and message template for every entry" do
    [ Auth::Errors, StripeIntegration::Errors, Notifications::Errors, Sms::Errors, RateLimit::Errors ].each do |catalog|
      definitions = catalog.constants(false).filter_map do |constant_name|
        value = catalog.const_get(constant_name)
        value if value.is_a?(catalog::Definition)
      end

      expect(definitions).not_to be_empty
      definitions.each do |definition|
        expect(definition.code).to be_present
        expect(Rack::Utils::SYMBOL_TO_STATUS_CODE).to have_key(definition.status)
        expect(definition.message_template).to be_present
      end
    end
  end

  it "produces DomainException instances with the catalog code and status" do
    exception = StripeIntegration::Errors.invalid_webhook_signature

    expect(exception).to be_a(DomainException)
    expect(exception).to have_attributes(
      code: StripeIntegration::ErrorCode::INVALID_WEBHOOK_SIGNATURE,
      status: :bad_request,
      message: StripeIntegration::Errors::INVALID_WEBHOOK_SIGNATURE.message_template,
    )
  end

  it "preserves templated SMS failure reasons through the catalog" do
    exception = Sms::Errors.retries_exhausted(error_class: SmsProvider::TemporaryError.name)

    expect(exception).to have_attributes(
      code: Sms::ErrorCode::RETRIES_EXHAUSTED,
      status: :unprocessable_content,
      message: "Retries exhausted: #{SmsProvider::TemporaryError.name}",
    )
  end
end
