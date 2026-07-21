# frozen_string_literal: true

require "swagger_helper"

RSpec.describe "Checkout Sessions", type: :request do
  let!(:business) { Business.create!(name: "Checkout Biz", sms_sender_name: "CHECKOUT") }
  let!(:oauth_application) do
    business.create_oauth_application!(
      name: "Checkout Biz API client",
      redirect_uri: "urn:ietf:wg:oauth:2.0:oob",
      scopes: "api",
    )
  end
  let!(:access_token) do
    Doorkeeper::AccessToken.create!(application: oauth_application, scopes: "api", expires_in: 1.hour)
  end
  let!(:stripe_connection) do
    business.create_stripe_connection!(stripe_account_id: "acct_checkout", access_token: "sk_test_connected")
  end

  path "/api/v1/checkout-sessions" do
    post "Create a Checkout Session" do
      tags "Checkout"
      description "Creates a payment Checkout Session for the authenticated Business. The customer phone is collected by Stripe. amount_cents must be at least 2500."
      consumes "application/json"
      produces "application/json"
      security [ bearerAuth: [] ]

      parameter name: :payload, in: :body, required: true, schema: {
        type: :object,
        properties: {
          checkout_session: {
            type: :object,
            properties: {
              amount_cents: {
                type: :integer,
                minimum: CheckoutSessionCreator::MINIMUM_AMOUNT_CENTS,
                example: CheckoutSessionCreator::MINIMUM_AMOUNT_CENTS,
              }
            },
            required: [ "amount_cents" ]
          }
        },
        required: [ "checkout_session" ]
      }

      response "201", "Checkout Session created" do
        schema "$ref" => "#/components/schemas/CheckoutSession"
        let(:Authorization) { "Bearer #{access_token.token}" }
        let(:payload) { { checkout_session: { amount_cents: 2500 } } }

        before do
          allow(Stripe::Checkout::Session).to receive(:create).and_return(
            Struct.new(:id, :url).new("cs_test_checkout", "https://checkout.stripe.test/session")
          )
        end

        run_test! do
          expect(Stripe::Checkout::Session).to have_received(:create).with(
            hash_including(
              metadata: { business_id: business.public_id },
              payment_intent_data: { metadata: { business_id: business.public_id } },
              phone_number_collection: { enabled: true },
            ),
            api_key: stripe_connection.access_token,
          )
        end
      end

      response "422", "Checkout validation or Stripe connection failure" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :checkout_amount_below_minimum,
          SwaggerErrorExample.domain(
            StripeIntegration::Errors.checkout_amount_below_minimum,
            details: { minimum_amount_cents: CheckoutSessionCreator::MINIMUM_AMOUNT_CENTS },
          )
        example "application/json", :stripe_account_not_connected,
          SwaggerErrorExample.domain(StripeIntegration::Errors.account_not_connected)
        example "application/json", :stripe_checkout_failed,
          SwaggerErrorExample.domain(StripeIntegration::Errors.checkout_failed)
        let(:Authorization) { "Bearer #{access_token.token}" }
        let(:payload) { { checkout_session: { amount_cents: CheckoutSessionCreator::MINIMUM_AMOUNT_CENTS - 1 } } }

        before { expect(Stripe::Checkout::Session).not_to receive(:create) }

        run_test! do |response|
          expect(response.parsed_body).to eq(
            "error" => {
              "code" => StripeIntegration::ErrorCode::CHECKOUT_AMOUNT_BELOW_MINIMUM,
              "message" => StripeIntegration::Errors::CHECKOUT_AMOUNT_BELOW_MINIMUM.message_template,
              "details" => { "minimum_amount_cents" => CheckoutSessionCreator::MINIMUM_AMOUNT_CENTS },
            },
          )
        end
      end

      response "401", "missing or invalid OAuth access token" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :invalid_token, SwaggerErrorExample.domain(Auth::Errors.invalid_token)
        let(:Authorization) { nil }
        let(:payload) { { checkout_session: { amount_cents: 2500 } } }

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
        let(:payload) { { checkout_session: { amount_cents: 2500 } } }

        before { stub_const("ApiRateLimiter::BUSINESS", { limit: 0, period: 1.minute }.freeze) }

        run_test!
      end
    end
  end
end
