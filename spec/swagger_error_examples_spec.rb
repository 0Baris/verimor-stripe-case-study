# frozen_string_literal: true

require "swagger_helper"
require "yaml"

RSpec.describe "Swagger error examples" do
  def documented_error_codes
    document = YAML.safe_load_file(Rails.root.join("swagger/v1/swagger.yaml"))

    document.fetch("paths").values.flat_map do |path_item|
      path_item.values.flat_map do |operation|
        next [] unless operation.is_a?(Hash)

        operation.fetch("responses", {}).values.flat_map do |response|
          response.fetch("content", {}).values.flat_map do |content|
            content.fetch("examples", {}).values.filter_map do |example|
              value = example.fetch("value")
              next unless value.is_a?(Hash)

              error = value["error"]
              error.is_a?(Hash) ? error["code"] : error
            end
          end
        end
      end
    end.uniq
  end

  it "uses the same catalog codes in generated OpenAPI examples" do
    catalog_codes = [
      Auth::ErrorCode,
      Notifications::ErrorCode,
      RateLimit::ErrorCode,
      Sms::ErrorCode,
      StripeIntegration::ErrorCode,
    ].flat_map { |catalog| catalog.constants(false).map { |name| catalog.const_get(name) } }.uniq

    expect(documented_error_codes).to all be_in(catalog_codes)
    expect(documented_error_codes).to include(
      Auth::Errors.invalid_credentials.code,
      Auth::Errors.invalid_request.code,
      Auth::Errors.invalid_token.code,
      Notifications::Errors.not_found.code,
      RateLimit::Errors.exceeded.code,
      StripeIntegration::Errors.invalid_webhook_signature.code,
    )
  end
end
