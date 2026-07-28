# frozen_string_literal: true

require "swagger_helper"

RSpec.describe "Stripe App UI backend", type: :request do
  let!(:business) { Business.create!(name: "UI Biz", email: "ui@example.com", password: "password123") }
  let!(:connection) do
    business.create_stripe_connection!(stripe_account_id: "acct_ui", scope: "restricted_api_key")
  end
  let(:signing_secret) { "whsec_ui_signing_secret" }

  def signed_payload(payload)
    timestamp = Time.current
    body = payload.to_json
    signature = Stripe::Webhook::Signature.compute_signature(timestamp, body, signing_secret)
    header = Stripe::Webhook::Signature.generate_header(timestamp, signature)
    [ body, header ]
  end

  path "/api/v1/stripe/ui/status" do
    post "Get Verimor status for the current Stripe account" do
      tags "Stripe"
      description "Accepts a Stripe signed UI extension request. No Business API token is required."
      consumes "application/json"
      produces "application/json"
      parameter name: :payload, in: :body, required: true, schema: {
        type: :object,
        required: %w[user_id account_id],
        properties: {
          user_id: { type: :string, example: "usr_test" },
          account_id: { type: :string, example: "acct_ui" },
        },
      }
      parameter name: :"Stripe-Signature", in: :header, required: true, schema: { type: :string }

      response "200", "connected status" do
        schema type: :object,
          properties: {
            connected: { type: :boolean },
            status: { type: :string, example: "connected" },
            stripe_account_id: { type: :string, example: "acct_ui" },
            last_notification: { nullable: true, type: :object },
          },
        required: %w[connected status stripe_account_id]
        let(:payload) { { user_id: "usr_test", account_id: "acct_ui" } }
        let(:"Stripe-Signature") { signed_payload(payload).last }
        before do
          allow(ENV).to receive(:fetch).and_call_original
          allow(ENV).to receive(:fetch).with("STRIPE_APP_SIGNING_SECRET").and_return(signing_secret)
        end

        run_test!
      end

      response "400", "invalid Stripe App signature" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :stripe_app_signature_invalid,
          SwaggerErrorExample.domain(StripeIntegration::Errors.app_signature_invalid)
        let(:payload) { { user_id: "usr_test", account_id: "acct_ui" } }
        let(:"Stripe-Signature") { "t=1,v1=invalid" }

        before do
          allow(ENV).to receive(:fetch).and_call_original
          allow(ENV).to receive(:fetch).with("STRIPE_APP_SIGNING_SECRET").and_return(signing_secret)
        end

        run_test!
      end

      response "404", "Stripe App installation not found" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :stripe_app_installation_not_found,
          SwaggerErrorExample.domain(StripeIntegration::Errors.app_installation_not_found)
        let(:payload) { { user_id: "usr_test", account_id: "acct_missing" } }
        let(:"Stripe-Signature") { signed_payload(payload).last }

        before do
          allow(ENV).to receive(:fetch).and_call_original
          allow(ENV).to receive(:fetch).with("STRIPE_APP_SIGNING_SECRET").and_return(signing_secret)
        end

        run_test!
      end

      response "429", "Stripe UI request rate limit exceeded" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :rate_limited, SwaggerErrorExample.domain(RateLimit::Errors.exceeded)
        let(:payload) { { user_id: "usr_test", account_id: "acct_ui" } }
        let(:"Stripe-Signature") { signed_payload(payload).last }
        before do
          stub_const("ApiRateLimiter::STRIPE_UI", { limit: 0, period: 1.minute }.freeze)
          allow(ENV).to receive(:fetch).and_call_original
          allow(ENV).to receive(:fetch).with("STRIPE_APP_SIGNING_SECRET").and_return(signing_secret)
        end

        run_test!
      end
    end
  end

  path "/api/v1/stripe/ui/link" do
    post "Link the current Stripe account to a Business" do
      tags "Stripe"
      description "Accepts a Stripe-signed account ID and one-time portal link code."
      consumes "application/json"
      produces "application/json"
      parameter name: :payload, in: :body, required: true, schema: {
        type: :object,
        required: %w[user_id account_id link_code],
        properties: {
          user_id: { type: :string, example: "usr_test" },
          account_id: { type: :string, example: "acct_ui" },
          link_code: { type: :string, example: "482913" },
          livemode: { type: :boolean, example: false },
        },
      }
      parameter name: :"Stripe-Signature", in: :header, required: true, schema: { type: :string }

      response "200", "restricted API key account linked" do
        schema type: :object,
          properties: {
            connected: { type: :boolean },
            stripe_account_id: { type: :string },
            scope: { type: :string, example: "restricted_api_key" },
          },
          required: %w[connected stripe_account_id scope]
        let(:payload) do
          raw_code, = StripeAppLinkCode.issue_for(business)
          { user_id: "usr_test", account_id: "acct_ui", link_code: raw_code, livemode: false }
        end
        let(:"Stripe-Signature") { signed_payload(payload).last }
        before do
          allow(ENV).to receive(:fetch).and_call_original
          allow(ENV).to receive(:fetch).with("STRIPE_APP_SIGNING_SECRET").and_return(signing_secret)
        end

        run_test!
      end

      response "400", "invalid code or signature" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :stripe_app_link_code_invalid,
          SwaggerErrorExample.domain(StripeIntegration::Errors.app_link_code_invalid)
        example "application/json", :stripe_app_signature_invalid,
          SwaggerErrorExample.domain(StripeIntegration::Errors.app_signature_invalid)
        let(:payload) { { account_id: "acct_ui", link_code: "bad" } }
        let(:"Stripe-Signature") { "t=1,v1=invalid" }
        before do
          allow(ENV).to receive(:fetch).and_call_original
          allow(ENV).to receive(:fetch).with("STRIPE_APP_SIGNING_SECRET").and_return(signing_secret)
        end

        run_test!
      end

      response "422", "expired code or account already linked" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :stripe_app_link_code_expired,
          SwaggerErrorExample.domain(StripeIntegration::Errors.app_link_code_expired)
        example "application/json", :stripe_account_already_connected,
          SwaggerErrorExample.domain(StripeIntegration::Errors.account_already_connected)
        let(:payload) { { user_id: "usr_test", account_id: "acct_ui", link_code: "000000" } }
        let!(:expired_link) do
          StripeAppLinkCode.create!(
            business:,
            token_digest: StripeAppLinkCode.digest("000000"),
            expires_at: 1.minute.ago,
          )
        end
        let(:"Stripe-Signature") { signed_payload(payload).last }
        before do
          allow(ENV).to receive(:fetch).and_call_original
          allow(ENV).to receive(:fetch).with("STRIPE_APP_SIGNING_SECRET").and_return(signing_secret)
          allow(Stripe::Webhook::Signature).to receive(:verify_header).and_return(true)
        end

        run_test!
      end

      response "429", "Stripe UI request rate limit exceeded" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :rate_limited, SwaggerErrorExample.domain(RateLimit::Errors.exceeded)
        let(:payload) { { user_id: "usr_test", account_id: "acct_ui", link_code: "000000" } }
        let(:"Stripe-Signature") { signed_payload(payload).last }
        before do
          stub_const("ApiRateLimiter::STRIPE_UI", { limit: 0, period: 1.minute }.freeze)
          allow(ENV).to receive(:fetch).and_call_original
          allow(ENV).to receive(:fetch).with("STRIPE_APP_SIGNING_SECRET").and_return(signing_secret)
        end

        run_test!
      end
    end
  end

  describe "CORS preflight" do
    it "returns 204 with wildcard origin" do
      options "/api/v1/stripe/ui/status"

      expect(response).to have_http_status(:no_content)
      expect(response.headers["Access-Control-Allow-Origin"]).to eq("*")
    end
  end

  describe "signed status request" do
    it "returns connected status without exposing tokens or phone numbers" do
      Notification.create!(
        business:,
        stripe_event_id: "evt_ui",
        stripe_payment_intent_id: "pi_ui",
        customer_phone: "+905555555555",
        amount_cents: 1500,
        currency: "try",
        message_body: "Özel mesaj",
      )
      payload, signature = signed_payload(user_id: "usr_test", account_id: "acct_ui")
      allow(ENV).to receive(:fetch).and_call_original
      allow(ENV).to receive(:fetch).with("STRIPE_APP_SIGNING_SECRET").and_return(signing_secret)

      post "/api/v1/stripe/ui/status", params: payload, headers: {
        "CONTENT_TYPE" => "application/json",
        "Stripe-Signature" => signature,
      }

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to include("connected" => true, "stripe_account_id" => "acct_ui")
      expect(response.body).not_to include("encrypted", "+905555555555", "Özel mesaj")
    end
  end

  describe "signed restricted-key link request" do
    it "links the signed Stripe account using a valid one-time code" do
      raw_code, = StripeAppLinkCode.issue_for(business)
      payload = { user_id: "usr_test", account_id: "acct_link", link_code: raw_code, livemode: false }
      body, signature = signed_payload(payload)
      allow(ENV).to receive(:fetch).and_call_original
      allow(ENV).to receive(:fetch).with("STRIPE_APP_SIGNING_SECRET").and_return(signing_secret)

      post "/api/v1/stripe/ui/link", params: body, headers: {
        "CONTENT_TYPE" => "application/json",
        "Stripe-Signature" => signature,
      }

      expect(response).to have_http_status(:ok)
      expect(business.reload.stripe_connection).to have_attributes(
        stripe_account_id: "acct_link",
        scope: "restricted_api_key",
        livemode: false,
      )
      expect(StripeAppLinkCode.last.used_at).to be_present
    end

    it "rejects an expired link code" do
      raw_code = "123456"
      StripeAppLinkCode.create!(business:, token_digest: StripeAppLinkCode.digest(raw_code), expires_at: 1.minute.ago)
      payload = { user_id: "usr_test", account_id: "acct_expired", link_code: raw_code }
      body, signature = signed_payload(payload)
      allow(ENV).to receive(:fetch).and_call_original
      allow(ENV).to receive(:fetch).with("STRIPE_APP_SIGNING_SECRET").and_return(signing_secret)

      post "/api/v1/stripe/ui/link", params: body, headers: {
        "CONTENT_TYPE" => "application/json",
        "Stripe-Signature" => signature,
      }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig("error", "code")).to eq("STRIPE_APP_LINK_CODE_EXPIRED")
    end

    it "rejects a link code that was not covered by the signature" do
      raw_code, record = StripeAppLinkCode.issue_for(business)
      body = {
        user_id: "usr_test",
        account_id: "acct_unsigned_link",
        link_code: raw_code,
        livemode: false,
      }.to_json
      _signed_body, signature = signed_payload(
        user_id: "usr_test",
        account_id: "acct_unsigned_link",
      )
      allow(ENV).to receive(:fetch).and_call_original
      allow(ENV).to receive(:fetch).with("STRIPE_APP_SIGNING_SECRET").and_return(signing_secret)

      post "/api/v1/stripe/ui/link", params: body, headers: {
        "CONTENT_TYPE" => "application/json",
        "Stripe-Signature" => signature,
      }

      expect(response).to have_http_status(:bad_request)
      expect(response.parsed_body.dig("error", "code")).to eq(StripeIntegration::ErrorCode::APP_SIGNATURE_INVALID)
      expect(record.reload.used_at).to be_nil
    end

    it "rate limits repeated account-link attempts" do
      stub_const("ApiRateLimiter::STRIPE_UI", { limit: 1, period: 1.minute }.freeze)
      body, signature = signed_payload(
        user_id: "usr_test",
        account_id: "acct_rate_limited_link",
        link_code: "000000",
      )
      allow(ENV).to receive(:fetch).and_call_original
      allow(ENV).to receive(:fetch).with("STRIPE_APP_SIGNING_SECRET").and_return(signing_secret)

      2.times do
        post "/api/v1/stripe/ui/link", params: body, headers: {
          "CONTENT_TYPE" => "application/json",
          "Stripe-Signature" => signature,
        }
      end

      expect(response).to have_http_status(:too_many_requests)
      expect(response.parsed_body.dig("error", "code")).to eq(RateLimit::ErrorCode::EXCEEDED)
    end
  end

  it "accepts the extension payload ordering when additional data is signed" do
    raw_code, = StripeAppLinkCode.issue_for(business)
    payload = {
      link_code: raw_code,
      livemode: false,
      user_id: "usr_test",
      account_id: "acct_extension_order",
    }
    body, signature = signed_payload(payload)
    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with("STRIPE_APP_SIGNING_SECRET").and_return(signing_secret)

    post "/api/v1/stripe/ui/link", params: body, headers: {
      "CONTENT_TYPE" => "application/json",
      "Stripe-Signature" => signature,
    }

    expect(response).to have_http_status(:ok)
    expect(business.reload.stripe_connection.stripe_account_id).to eq("acct_extension_order")
  end
end
