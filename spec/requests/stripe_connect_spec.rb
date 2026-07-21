# frozen_string_literal: true

require "swagger_helper"
require "uri"

RSpec.describe "Stripe Connect", type: :request do
  let!(:business) { Business.create!(name: "Connect Biz", sms_sender_name: "CONN") }
  let!(:oauth_application) do
    business.create_oauth_application!(
      name: "Connect Biz API client",
      redirect_uri: "urn:ietf:wg:oauth:2.0:oob",
      scopes: "api",
    )
  end
  let!(:access_token) do
    Doorkeeper::AccessToken.create!(application: oauth_application, scopes: "api", expires_in: 1.hour)
  end

  path "/api/v1/stripe/connect" do
    get "Start Stripe Connect OAuth" do
      tags "StripeConnect"
      description "Creates a short-lived signed state for the authenticated Business and redirects to Stripe."
      produces "application/json"
      security [ bearerAuth: [] ]
      parameter name: :redirect, in: :query, type: :boolean, required: false,
                description: "Set false to receive authorize_url JSON instead of a browser redirect"

      response "302", "redirect to Stripe" do
        header "Location", schema: { type: :string, format: :uri }
        let(:Authorization) { "Bearer #{access_token.token}" }

        before do
          allow(ENV).to receive(:fetch).and_call_original
          allow(ENV).to receive(:fetch).with("STRIPE_OAUTH_CLIENT_ID").and_return("ca_test")
        end

        run_test! do |response|
          state = URI.decode_www_form(URI.parse(response.location).query).to_h.fetch("state")
          expect(StripeConnectState.business_id(state)).to eq(business.id)
          expect(URI.decode_www_form(URI.parse(response.location).query).to_h.fetch("redirect_uri")).to include("/api/v1/stripe/connect/callback")
        end
      end

      response "200", "Stripe authorization URL for Swagger" do
        schema type: :object,
          properties: { authorize_url: { type: :string, format: :uri } },
          required: [ "authorize_url" ]
        let(:Authorization) { "Bearer #{access_token.token}" }
        let(:redirect) { false }

        before do
          allow(ENV).to receive(:fetch).and_call_original
          allow(ENV).to receive(:fetch).with("STRIPE_OAUTH_CLIENT_ID").and_return("ca_test")
        end

        run_test! do |response|
          expect(response.parsed_body.fetch("authorize_url")).to start_with("https://connect.stripe.com/oauth/authorize?")
        end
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
  end

  path "/api/v1/stripe/connect/callback" do
    get "Stripe Connect OAuth callback" do
      tags "StripeConnect"
      description "Stripe redirects here with an authorization code and a short-lived signed state."
      produces "application/json"

      parameter name: :code, in: :query, type: :string, required: true
      parameter name: :state, in: :query, type: :string, required: true,
                description: "Short-lived state signed by this application"

      response "401", "invalid or expired state" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :invalid_state,
          SwaggerErrorExample.domain(StripeIntegration::Errors.connect_state_invalid)

        let(:code) { "ac_test" }
        let(:state) { "invalid" }

        run_test!
      end

      response "200", "connected" do
        schema "$ref" => "#/components/schemas/StripeConnection"

        let(:code) { "ac_test" }
        let(:state) { StripeConnectState.generate(business_id: business.id) }
        let(:oauth_response) do
          Struct.new(:stripe_user_id, :access_token, :refresh_token).new(
            "acct_test", "access_token_test", "refresh_token_test"
          )
        end

        before do
          allow(Stripe::OAuth).to receive(:token).with(
            grant_type: "authorization_code", code: "ac_test"
          ).and_return(oauth_response)
        end

        run_test! do
          connection = business.reload.stripe_connection
          expect(connection.access_token).to eq("access_token_test")

          stored_token = ActiveRecord::Base.connection.select_value(
            "SELECT access_token FROM stripe_connections WHERE id = #{connection.id}"
          )
          expect(stored_token).not_to include("access_token_test")
        end
      end

      response "422", "Stripe account is connected to another Business" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :account_already_connected,
          SwaggerErrorExample.domain(StripeIntegration::Errors.account_already_connected)
        let(:code) { "ac_conflict" }
        let(:state) { StripeConnectState.generate(business_id: business.id) }
        let!(:other_business) { Business.create!(name: "Other Connect Biz") }
        let!(:other_connection) do
          other_business.create_stripe_connection!(
            stripe_account_id: "acct_already_connected", access_token: "sk_other"
          )
        end
        let(:oauth_response) do
          Struct.new(:stripe_user_id, :access_token, :refresh_token).new(
            "acct_already_connected", "access_token_test", "refresh_token_test"
          )
        end

        before do
          allow(Stripe::OAuth).to receive(:token).with(
            grant_type: "authorization_code", code: "ac_conflict"
          ).and_return(oauth_response)
        end

        run_test! do
          expect(JSON.parse(response.body).dig("error", "code")).to eq(StripeIntegration::ErrorCode::ACCOUNT_ALREADY_CONNECTED)
        end
      end

      response "429", "callback rate limit exceeded" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :rate_limited, SwaggerErrorExample.domain(RateLimit::Errors.exceeded)
        header "Retry-After", schema: { type: :integer }
        header "RateLimit-Limit", schema: { type: :integer }
        header "RateLimit-Remaining", schema: { type: :integer }
        header "RateLimit-Reset", schema: { type: :integer }
        let(:code) { "ac_limited" }
        let(:state) { "limited" }

        before { stub_const("ApiRateLimiter::PUBLIC_CALLBACK", { limit: 0, period: 1.minute }.freeze) }

        run_test!
      end
    end
  end
end
