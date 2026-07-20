# frozen_string_literal: true

require "swagger_helper"

RSpec.describe "Businesses", type: :request do
  path "/api/v1/businesses" do
    post "Register a business" do
      tags "Businesses"
      description "Creates a business and one-time API credentials. No auth required."
      consumes "application/json"
      produces "application/json"

      parameter name: :payload, in: :body, schema: {
        type: :object,
        properties: {
          business: {
            type: :object,
            properties: {
              name: { type: :string, example: "Kırtasiye AŞ" },
              sms_sender_name: { type: :string, example: "KIRTASIYE" }
            },
            required: %w[name]
          }
        },
        required: %w[business]
      }

      response "201", "created" do
        schema "$ref" => "#/components/schemas/BusinessRegistration"

        let(:payload) do
          { business: { name: "Kırtasiye AŞ", sms_sender_name: "KIRTASIYE" } }
        end

        run_test!
      end

      response "422", "validation error" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :validation_error,
          SwaggerErrorExample.domain(Auth::Errors.validation_error, details: { business: "Name can't be blank" })

        let(:payload) { { business: { name: "" } } }

        run_test!
      end

      response "429", "registration rate limit exceeded" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :rate_limited, SwaggerErrorExample.domain(RateLimit::Errors.exceeded)
        header "Retry-After", schema: { type: :integer }
        header "RateLimit-Limit", schema: { type: :integer }
        header "RateLimit-Remaining", schema: { type: :integer }
        header "RateLimit-Reset", schema: { type: :integer }
        let(:payload) { { business: { name: "Limited registration" } } }

        before { stub_const("ApiRateLimiter::REGISTRATION", { limit: 0, period: 1.minute }.freeze) }

        run_test!
      end
    end
  end
end
