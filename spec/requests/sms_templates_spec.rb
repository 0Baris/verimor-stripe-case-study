# frozen_string_literal: true

require "swagger_helper"

RSpec.describe "SMS Templates", type: :request do
  let!(:business) { Business.create!(name: "Template Biz", sms_sender_name: "TEMPLATE") }
  let!(:oauth_application) do
    business.create_oauth_application!(
      name: "Template Biz API client",
      redirect_uri: "urn:ietf:wg:oauth:2.0:oob",
      scopes: "api",
    )
  end
  let!(:access_token) do
    Doorkeeper::AccessToken.create!(application: oauth_application, scopes: "api", expires_in: 1.hour)
  end

  path "/api/v1/sms-template" do
    get "Get the current Business SMS template" do
      tags "SMS Templates"
      produces "application/json"
      security [ bearerAuth: [] ]

      response "200", "template configured" do
        schema "$ref" => "#/components/schemas/SmsTemplate"
        let(:Authorization) { "Bearer #{access_token.token}" }

        run_test! do |response|
          expect(response.parsed_body.dig("sms_template", "message")).to include(SmsTemplate::AMOUNT_PLACEHOLDER)
        end
      end

      response "404", "template not configured" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :not_found,
          SwaggerErrorExample.domain(Sms::Errors.template_not_found, details: { resource: "sms_template" })
        let(:Authorization) { "Bearer #{access_token.token}" }

        before { business.sms_templates.destroy_all }

        run_test!
      end

      response "401", "missing or invalid OAuth access token" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :invalid_token, SwaggerErrorExample.domain(Auth::Errors.invalid_token)
        let(:Authorization) { nil }

        run_test!
      end

      response "429", "Business rate limit exceeded" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :rate_limited, SwaggerErrorExample.domain(RateLimit::Errors.exceeded)
        header "Retry-After", schema: { type: :integer }
        header "RateLimit-Limit", schema: { type: :integer }
        header "RateLimit-Remaining", schema: { type: :integer }
        header "RateLimit-Reset", schema: { type: :integer }
        let(:Authorization) { "Bearer #{access_token.token}" }

        before { stub_const("ApiRateLimiter::BUSINESS", { limit: 0, period: 1.minute }.freeze) }

        run_test!
      end
    end

    put "Create or update the current Business SMS template" do
      tags "SMS Templates"
      consumes "application/json"
      produces "application/json"
      security [ bearerAuth: [] ]

      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/SmsTemplateRequest" }

      response "200", "template saved" do
        schema "$ref" => "#/components/schemas/SmsTemplate"
        let(:Authorization) { "Bearer #{access_token.token}" }
        let(:payload) do
          { sms_template: { sender: "KIRTASIYE", message: "Ödemeniz alındı: {tutar}" } }
        end

        run_test! do
          expect(business.reload.sms_sender_name).to eq("KIRTASIYE")
          expect(business.sms_templates.payment_succeeded.first.body).to include("{tutar}")
        end
      end

      response "422", "template validation failed" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :amount_placeholder_required,
          SwaggerErrorExample.domain(
            Sms::Errors.amount_placeholder_required,
            details: { placeholder: SmsTemplate::AMOUNT_PLACEHOLDER },
          )
        example "application/json", :sms_validation,
          SwaggerErrorExample.domain(Sms::Errors.validation_error)
        let(:Authorization) { "Bearer #{access_token.token}" }
        let(:payload) { { sms_template: { sender: "KIRTASIYE", message: "Ödemeniz alındı" } } }

        run_test! do |response|
          expect(response.parsed_body).to eq(
            "error" => {
              "code" => Sms::ErrorCode::AMOUNT_PLACEHOLDER_REQUIRED,
              "message" => Sms::Errors.amount_placeholder_required.message,
              "details" => { "placeholder" => SmsTemplate::AMOUNT_PLACEHOLDER },
            },
          )
        end
      end

      response "401", "missing or invalid OAuth access token" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :invalid_token, SwaggerErrorExample.domain(Auth::Errors.invalid_token)
        let(:Authorization) { nil }
        let(:payload) { { sms_template: { sender: "KIRTASIYE", message: "Ödemeniz alındı: {tutar}" } } }

        run_test!
      end

      response "429", "Business rate limit exceeded" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :rate_limited, SwaggerErrorExample.domain(RateLimit::Errors.exceeded)
        header "Retry-After", schema: { type: :integer }
        header "RateLimit-Limit", schema: { type: :integer }
        header "RateLimit-Remaining", schema: { type: :integer }
        header "RateLimit-Reset", schema: { type: :integer }
        let(:Authorization) { "Bearer #{access_token.token}" }
        let(:payload) { { sms_template: { sender: "LIMIT", message: "Limited" } } }

        before { stub_const("ApiRateLimiter::BUSINESS", { limit: 0, period: 1.minute }.freeze) }

        run_test!
      end
    end
  end
end
