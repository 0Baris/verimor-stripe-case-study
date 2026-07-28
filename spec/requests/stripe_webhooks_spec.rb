# frozen_string_literal: true

require "swagger_helper"

RSpec.describe "Stripe Webhooks", type: :request do
  let!(:business) { Business.create!(name: "Webhook Biz", sms_sender_name: "WEBHOOK", demo_credits: 100) }
  let!(:stripe_connection) do
    business.create_stripe_connection!(
      stripe_account_id: "acct_webhook",
      scope: "restricted_api_key",
      webhook_signing_secret: "whsec_test",
    )
  end
  let!(:template) { business.sms_templates.payment_succeeded.first }
  let(:webhook_public_id) { stripe_connection.webhook_public_id }
  let(:webhook_path) { "/api/v1/stripe/webhooks/#{webhook_public_id}" }
  let(:payload) { { id: "evt_paid" } }
  let(:stripe_event) do
    session = Struct.new(
      :payment_status, :metadata, :payment_intent, :customer_details, :amount_total, :currency,
    ).new(
      Stripe::EventType::PAID, {}, "pi_paid",
      Struct.new(:phone).new("+905551112233"), 1250, "try",
    )
    Struct.new(:id, :type, :account, :data).new(
      "evt_paid", Stripe::EventType::CHECKOUT_SESSION_COMPLETED, nil,
      Struct.new(:object).new(session),
    )
  end

  before do
    allow(Stripe::Webhook).to receive(:construct_event).and_return(stripe_event)
  end

  path "/api/v1/stripe/webhooks/{webhook_public_id}" do
    post "Receive a Business webhook event" do
      tags "Webhooks"
      description <<~DESCRIPTION
        Business-specific Stripe endpoint. Tenant resolution uses the URL webhook_public_id and that connection's signing secret. event.account is optional and is checked only when present. Supported SMS events are checkout.session.completed, checkout.session.expired, payment_intent.payment_failed and charge.refunded. account.application.deauthorized updates installation state without sending SMS. payment_intent.succeeded is recorded as ignored to avoid duplicate success SMS. Valid supported, ignored and duplicate events always receive 202 Accepted.
      DESCRIPTION
      consumes "application/json"
      produces "application/json"

      parameter name: :webhook_public_id, in: :path, type: :string, required: true, example: "f91c7a2e..."
      parameter name: :"Stripe-Signature", in: :header, type: :string, required: true
      parameter name: :payload, in: :body, required: true, schema: {
        type: :object,
        description: "Raw Stripe event payload. Stripe-Signature must be computed from the exact bytes of this body.",
        properties: { id: { type: :string, example: "evt_123" } },
        required: [ "id" ],
      }

      response "202", "accepted supported, ignored or duplicate event" do
        schema "$ref" => "#/components/schemas/WebhookAccepted"
        let(:"Stripe-Signature") { "t=123,v1=test" }

        run_test! do
          notification = business.notifications.find_by!(stripe_payment_intent_id: "pi_paid")
          webhook_delivery = StripeWebhookDelivery.last
          expect(SendSmsJob.jobs.map { |job| job["args"] }).to include([ business.id, notification.id ])
          expect(webhook_delivery).to have_attributes(
            raw_payload: payload.to_json,
            stripe_signature: "t=123,v1=test",
            stripe_event_id: "evt_paid",
            event_type: Stripe::EventType::CHECKOUT_SESSION_COMPLETED,
            stripe_account_id: "acct_webhook",
            status: "processed",
          )
          expect(notification).to have_attributes(
            sender: "WEBHOOK",
            customer_phone: "+905551112233",
            amount_cents: 1250,
            currency: "TRY",
            message_body: "Ödemeniz alındı: 12.50 TRY",
          )
        end
      end

      response "400", "invalid signature, account mismatch, or unknown webhook" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :invalid_signature,
          SwaggerErrorExample.domain(StripeIntegration::Errors.invalid_webhook_signature)
        example "application/json", :unknown_business,
          SwaggerErrorExample.domain(StripeIntegration::Errors.unknown_webhook_business)
        example "application/json", :webhook_account_mismatch,
          SwaggerErrorExample.domain(StripeIntegration::Errors.webhook_account_mismatch)
        let(:"Stripe-Signature") { "t=123,v1=invalid" }

        before do
          allow(Stripe::Webhook).to receive(:construct_event).and_raise(
            Stripe::SignatureVerificationError.new("Invalid signature", "t=123,v1=invalid"),
          )
        end

        run_test!
      end

      response "409", "payment is already associated with another Business" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :payment_conflict,
          SwaggerErrorExample.domain(StripeIntegration::Errors.webhook_payment_conflict)
        let(:"Stripe-Signature") { "t=123,v1=test" }
        let!(:other_business) { Business.create!(name: "Conflicting Webhook Business") }
        let!(:conflicting_notification) do
          Notification.create!(
            business: other_business,
            stripe_event_id: "evt_other_business",
            stripe_payment_intent_id: "pi_paid",
          )
        end

        run_test!
      end

      response "422", "webhook secret is not configured" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :webhook_secret_not_configured,
          SwaggerErrorExample.domain(StripeIntegration::Errors.webhook_secret_not_configured)
        example "application/json", :webhook_secret_invalid,
          SwaggerErrorExample.domain(StripeIntegration::Errors.webhook_secret_invalid)
        let(:"Stripe-Signature") { "t=123,v1=test" }

        before do
          stripe_connection.update_columns(webhook_signing_secret: nil)
        end

        run_test!
      end

      response "413", "webhook payload is too large" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :webhook_payload_too_large,
          SwaggerErrorExample.domain(StripeIntegration::Errors.webhook_payload_too_large)
        let(:"Stripe-Signature") { "t=123,v1=test" }
        before { stub_const("Stripe::Credential::MAX_WEBHOOK_PAYLOAD_BYTES", 1) }

        run_test!
      end
    end
  end

  it "accepts a valid account-scoped event without event.account" do
    post webhook_path, params: payload.to_json, headers: { "CONTENT_TYPE" => "application/json", "Stripe-Signature" => "t=123,v1=test" }

    expect(response).to have_http_status(:accepted)
    expect(business.notifications.where(stripe_payment_intent_id: "pi_paid")).to exist
  end

  it "rejects an unknown webhook public id" do
    post "/api/v1/stripe/webhooks/missing", params: payload.to_json,
      headers: { "CONTENT_TYPE" => "application/json", "Stripe-Signature" => "t=123,v1=test" }

    expect(response).to have_http_status(:bad_request)
    expect(response.parsed_body.dig("error", "code")).to eq(StripeIntegration::ErrorCode::UNKNOWN_WEBHOOK_BUSINESS)
  end

  it "rejects an event account that does not match the connection" do
    stripe_event.account = "acct_other"

    post webhook_path, params: payload.to_json, headers: { "CONTENT_TYPE" => "application/json", "Stripe-Signature" => "t=123,v1=test" }

    expect(response).to have_http_status(:bad_request)
    expect(response.parsed_body.dig("error", "code")).to eq(StripeIntegration::ErrorCode::WEBHOOK_ACCOUNT_MISMATCH)
    expect(StripeWebhookDelivery.last.processing_error).to eq(StripeIntegration::ErrorCode::WEBHOOK_ACCOUNT_MISMATCH)
    expect(Notification.count).to eq(0)
  end

  it "rejects an invalid Stripe signature" do
    allow(Stripe::Webhook).to receive(:construct_event).and_raise(
      Stripe::SignatureVerificationError.new("Invalid signature", "t=123,v1=invalid"),
    )

    post webhook_path, params: payload.to_json, headers: { "CONTENT_TYPE" => "application/json", "Stripe-Signature" => "t=123,v1=invalid" }

    expect(response).to have_http_status(:bad_request)
    expect(response.parsed_body.dig("error", "code")).to eq(StripeIntegration::ErrorCode::INVALID_WEBHOOK_SIGNATURE)
    expect(StripeWebhookDelivery.last).to have_attributes(
      status: "rejected",
      processing_error: StripeIntegration::ProcessingReason::INVALID_SIGNATURE,
      raw_payload: payload.to_json,
      stripe_signature: "t=123,v1=invalid",
    )
  end

  it "rejects an oversized payload before storing a delivery" do
    stub_const("Stripe::Credential::MAX_WEBHOOK_PAYLOAD_BYTES", 10)

    expect {
      post webhook_path, params: payload.to_json, headers: {
        "CONTENT_TYPE" => "application/json",
        "Stripe-Signature" => "t=123,v1=test",
      }
    }.not_to change(StripeWebhookDelivery, :count)

    expect(response).to have_http_status(:content_too_large)
    expect(response.parsed_body.dig("error", "code")).to eq(
      StripeIntegration::ErrorCode::WEBHOOK_PAYLOAD_TOO_LARGE,
    )
  end

  it "accepts a duplicate payment without creating another notification or job" do
    2.times do
      post webhook_path, params: payload.to_json, headers: { "CONTENT_TYPE" => "application/json", "Stripe-Signature" => "t=123,v1=test" }
      expect(response).to have_http_status(:accepted)
    end

    expect(response.parsed_body).to include("accepted" => true, "duplicate" => true, "ignored" => false)
    expect(business.notifications.where(stripe_payment_intent_id: "pi_paid").count).to eq(1)
    expect(SendSmsJob.jobs.size).to eq(1)
  end

  it "uses the URL tenant and ignores metadata" do
    stripe_event.data.object.metadata = { "business_id" => "another-business" }

    post webhook_path, params: payload.to_json, headers: { "CONTENT_TYPE" => "application/json", "Stripe-Signature" => "t=123,v1=test" }

    expect(response).to have_http_status(:accepted)
    expect(business.notifications.where(stripe_payment_intent_id: "pi_paid")).to exist
  end

  it "accepts an unpaid event without creating a notification" do
    stripe_event.data.object.payment_status = "unpaid"

    post webhook_path, params: payload.to_json, headers: { "CONTENT_TYPE" => "application/json", "Stripe-Signature" => "t=123,v1=test" }

    expect(response).to have_http_status(:accepted)
    expect(response.parsed_body).to include("accepted" => true, "ignored" => true)
    expect(Notification.count).to eq(0)
  end

  it "records unsupported events as ignored with a processing reason" do
    stripe_event.type = Stripe::EventType::PAYMENT_INTENT_SUCCEEDED

    post webhook_path, params: payload.to_json,
      headers: { "CONTENT_TYPE" => "application/json", "Stripe-Signature" => "t=123,v1=test" }

    expect(response).to have_http_status(:accepted)
    expect(response.parsed_body).to include("accepted" => true, "ignored" => true)
    expect(StripeWebhookDelivery.last).to have_attributes(status: "ignored", processing_error: "unsupported_event")
  end
end
