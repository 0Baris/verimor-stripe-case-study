# frozen_string_literal: true

require "swagger_helper"

RSpec.describe "Stripe Webhooks", type: :request do
  let!(:business) { Business.create!(name: "Webhook Biz", sms_sender_name: "WEBHOOK") }
  let!(:stripe_connection) do
    business.create_stripe_connection!(stripe_account_id: "acct_webhook", access_token: "sk_test_connected")
  end
  let!(:template) { business.sms_templates.payment_succeeded.first }
  let(:payload) { { id: "evt_paid" } }
  let(:stripe_event) do
    session = Struct.new(
      :payment_status, :metadata, :payment_intent, :customer_details, :amount_total, :currency,
    ).new(
      Stripe::EventType::PAID, nil, "pi_paid",
      Struct.new(:phone).new("+905551112233"), 1250, "try",
    )
    Struct.new(:id, :type, :account, :data).new(
      "evt_paid", Stripe::EventType::CHECKOUT_SESSION_COMPLETED, stripe_connection.stripe_account_id,
      Struct.new(:object).new(session),
    )
  end

  path "/api/v1/webhooks/stripe" do
    post "Receive a Stripe event" do
      tags "Webhooks"
      description "Stripe calls this endpoint with the raw signed POST body. Tenant resolution uses event.account matched to StripeConnection.stripe_account_id; metadata.business_id is ignored. Valid events always receive 202 Accepted, including duplicates."
      consumes "application/json"
      produces "application/json"

      parameter name: :"Stripe-Signature", in: :header, type: :string, required: true
      parameter name: :payload, in: :body, required: true, schema: {
        type: :object,
        description: "Raw Stripe event payload. Stripe-Signature must be computed from the exact bytes of this body.",
        properties: { id: { type: :string, example: "evt_123" } },
        required: [ "id" ]
      }

      response "202", "accepted paid Checkout event" do
        schema "$ref" => "#/components/schemas/WebhookAccepted"
        let(:"Stripe-Signature") { "t=123,v1=test" }

        before do
          allow(ENV).to receive(:fetch).and_call_original
          allow(ENV).to receive(:fetch).with("STRIPE_WEBHOOK_SECRET").and_return("whsec_test")
          allow(Stripe::Webhook).to receive(:construct_event).and_return(stripe_event)
        end

        run_test! do
          notification = business.notifications.find_by!(stripe_payment_intent_id: "pi_paid")
          webhook_delivery = StripeWebhookDelivery.last
          expect(SendSmsJob.jobs.map { |job| job["args"] }).to include([ notification.id ])
          expect(webhook_delivery).to have_attributes(
            raw_payload: payload.to_json,
            stripe_signature: "t=123,v1=test",
            stripe_event_id: "evt_paid",
            event_type: Stripe::EventType::CHECKOUT_SESSION_COMPLETED,
            stripe_account_id: "acct_webhook",
            status: "processed",
          )
          expect(webhook_delivery.processed_at).to be_present
          expect(notification).to have_attributes(
            sender: "WEBHOOK",
            customer_phone: "+905551112233",
            amount_cents: 1250,
            currency: "TRY",
            message_body: "Ödemeniz alındı: 12.50 TRY",
          )
        end
      end

      response "400", "invalid signature or tenant" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :invalid_signature,
          SwaggerErrorExample.domain(StripeIntegration::Errors.invalid_webhook_signature)
        example "application/json", :unknown_business,
          SwaggerErrorExample.domain(StripeIntegration::Errors.unknown_webhook_business)
        let(:"Stripe-Signature") { "t=123,v1=invalid" }

        before do
          allow(ENV).to receive(:fetch).and_call_original
          allow(ENV).to receive(:fetch).with("STRIPE_WEBHOOK_SECRET").and_return("whsec_test")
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

        before do
          allow(ENV).to receive(:fetch).and_call_original
          allow(ENV).to receive(:fetch).with("STRIPE_WEBHOOK_SECRET").and_return("whsec_test")
          allow(Stripe::Webhook).to receive(:construct_event).and_return(stripe_event)
        end

        run_test!
      end
    end
  end

  it "accepts a duplicate POST without creating another notification" do
    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with("STRIPE_WEBHOOK_SECRET").and_return("whsec_test")
    allow(Stripe::Webhook).to receive(:construct_event).and_return(stripe_event)

    2.times do
      post "/api/v1/webhooks/stripe", params: payload.to_json,
        headers: { "CONTENT_TYPE" => "application/json", "Stripe-Signature" => "t=123,v1=test" }
      expect(response).to have_http_status(:accepted)
    end

    expect(JSON.parse(response.body)).to include("accepted" => true, "duplicate" => true, "ignored" => false)
    expect(business.notifications.where(stripe_payment_intent_id: "pi_paid").count).to eq(1)
    expect(SendSmsJob.jobs.size).to eq(1)
    expect(StripeWebhookDelivery.where(stripe_event_id: "evt_paid").pluck(:status)).to contain_exactly(
      "processed", "duplicate",
    )
  end

  it "verifies a genuine Stripe signature before accepting an ignored event" do
    raw_payload = {
      id: "evt_signed",
      object: "event",
      type: "invoice.paid",
      data: { object: { id: "in_signed", object: "invoice" } },
    }.to_json
    timestamp = Time.current
    secret = "whsec_test"
    signature = Stripe::Webhook::Signature.compute_signature(timestamp, raw_payload, secret)
    header = Stripe::Webhook::Signature.generate_header(timestamp, signature)

    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with("STRIPE_WEBHOOK_SECRET").and_return(secret)

    post "/api/v1/webhooks/stripe", params: raw_payload,
      headers: { "CONTENT_TYPE" => "application/json", "Stripe-Signature" => header }

    expect(response).to have_http_status(:accepted)
    expect(response.parsed_body).to include("accepted" => true, "ignored" => true)
    expect(StripeWebhookDelivery.last).to have_attributes(
      raw_payload: raw_payload,
      stripe_event_id: "evt_signed",
      event_type: "invoice.paid",
      status: "ignored",
    )
  end

  it "rejects a signed payload after its body is changed" do
    secret = "whsec_test"
    original_payload = {
      id: "evt_mutated",
      object: "event",
      type: "invoice.paid",
      data: { object: { id: "in_mutated", object: "invoice" } },
    }.to_json
    timestamp = Time.current
    signature = Stripe::Webhook::Signature.compute_signature(timestamp, original_payload, secret)
    header = Stripe::Webhook::Signature.generate_header(timestamp, signature)

    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with("STRIPE_WEBHOOK_SECRET").and_return(secret)

    mutated_payload = original_payload.sub("invoice.paid", "checkout.session.completed")
    post "/api/v1/webhooks/stripe", params: mutated_payload,
      headers: { "CONTENT_TYPE" => "application/json", "Stripe-Signature" => header }

    expect(response).to have_http_status(:bad_request)
    expect(response.parsed_body.dig("error", "code")).to eq(
      StripeIntegration::ErrorCode::INVALID_WEBHOOK_SIGNATURE,
    )
    expect(Notification.count).to eq(0)
    expect(StripeWebhookDelivery.last).to have_attributes(
      raw_payload: mutated_payload,
      status: "rejected",
      processing_error: "invalid_signature",
    )
  end

  it "recovers an unqueued notification on Stripe's retry after Redis is unavailable" do
    allow(SendSmsJob).to receive(:perform_async).and_raise(RedisClient::CannotConnectError, "Redis unavailable")

    expect { StripeWebhookProcessor.call(stripe_event) }
      .to raise_error(RedisClient::CannotConnectError, "Redis unavailable")

    notification = business.notifications.find_by!(stripe_payment_intent_id: "pi_paid")
    expect(notification.sms_enqueued_at).to be_nil

    allow(SendSmsJob).to receive(:perform_async).and_return("jid_recovered")
    result = StripeWebhookProcessor.call(stripe_event)

    expect(result).to have_attributes(accepted?: true, duplicate?: true, ignored?: false)
    expect(notification.reload).to have_attributes(sms_job_id: "jid_recovered")
    expect(notification.sms_enqueued_at).to be_present
  end

  it "accepts an unpaid POST but does not create a notification" do
    unpaid = stripe_event.dup
    unpaid.data.object.payment_status = "unpaid"
    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with("STRIPE_WEBHOOK_SECRET").and_return("whsec_test")
    allow(Stripe::Webhook).to receive(:construct_event).and_return(unpaid)

    post "/api/v1/webhooks/stripe", params: payload.to_json,
      headers: { "CONTENT_TYPE" => "application/json", "Stripe-Signature" => "t=123,v1=test" }

    expect(response).to have_http_status(:accepted)
    expect(JSON.parse(response.body)).to include("accepted" => true, "ignored" => true)
    expect(Notification.count).to eq(0)
  end

  it "rejects a POST without a Connect account" do
    mismatched = stripe_event.dup
    mismatched.account = nil
    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with("STRIPE_WEBHOOK_SECRET").and_return("whsec_test")
    allow(Stripe::Webhook).to receive(:construct_event).and_return(mismatched)

    post "/api/v1/webhooks/stripe", params: payload.to_json,
      headers: { "CONTENT_TYPE" => "application/json", "Stripe-Signature" => "t=123,v1=test" }

    expect(response).to have_http_status(:bad_request)
    expect(JSON.parse(response.body).dig("error", "code")).to eq(StripeIntegration::ErrorCode::UNKNOWN_WEBHOOK_BUSINESS)
  end

  it "rejects a POST for an unknown connected account" do
    unknown_business = stripe_event.dup
    unknown_business.account = "acct_missing"
    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with("STRIPE_WEBHOOK_SECRET").and_return("whsec_test")
    allow(Stripe::Webhook).to receive(:construct_event).and_return(unknown_business)

    post "/api/v1/webhooks/stripe", params: payload.to_json,
      headers: { "CONTENT_TYPE" => "application/json", "Stripe-Signature" => "t=123,v1=test" }

    expect(response).to have_http_status(:bad_request)
    expect(JSON.parse(response.body).dig("error", "code")).to eq(StripeIntegration::ErrorCode::UNKNOWN_WEBHOOK_BUSINESS)
  end

  it "resolves the tenant from the Connect account and ignores metadata" do
    other_business = Business.create!(name: "Other Webhook Business", sms_sender_name: "OTHER")
    other_business.create_stripe_connection!(stripe_account_id: "acct_other_business", access_token: "sk_test_other")
    cross_tenant = stripe_event.dup
    cross_tenant.account = "acct_other_business"
    cross_tenant.data.object.metadata = { "business_id" => business.public_id }
    cross_tenant.data.object.payment_intent = "pi_other_business"

    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with("STRIPE_WEBHOOK_SECRET").and_return("whsec_test")
    allow(Stripe::Webhook).to receive(:construct_event).and_return(cross_tenant)

    post "/api/v1/webhooks/stripe", params: payload.to_json,
      headers: { "CONTENT_TYPE" => "application/json", "Stripe-Signature" => "t=123,v1=test" }

    expect(response).to have_http_status(:accepted)
    expect(other_business.notifications.count).to eq(1)
    expect(other_business.notifications.first.sender).to eq("OTHER")
    expect(business.notifications).to be_empty
    expect(SendSmsJob.jobs.size).to eq(1)
  end

  it "ignores payment_intent.succeeded even with matching metadata" do
    payment_intent_event = stripe_event.dup
    payment_intent_event.type = Stripe::EventType::PAYMENT_INTENT_SUCCEEDED
    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with("STRIPE_WEBHOOK_SECRET").and_return("whsec_test")
    allow(Stripe::Webhook).to receive(:construct_event).and_return(payment_intent_event)

    post "/api/v1/webhooks/stripe", params: payload.to_json,
      headers: { "CONTENT_TYPE" => "application/json", "Stripe-Signature" => "t=123,v1=test" }

    expect(response).to have_http_status(:accepted)
    expect(response.parsed_body).to include("accepted" => true, "duplicate" => false, "ignored" => true)
    expect(Notification.count).to eq(0)
    expect(SendSmsJob.jobs).to be_empty
  end

  it "rejects a POST with an invalid Stripe signature" do
    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with("STRIPE_WEBHOOK_SECRET").and_return("whsec_test")
    allow(Stripe::Webhook).to receive(:construct_event).and_raise(
      Stripe::SignatureVerificationError.new("Invalid signature", "t=123,v1=invalid"),
    )

    post "/api/v1/webhooks/stripe", params: payload.to_json,
      headers: { "CONTENT_TYPE" => "application/json", "Stripe-Signature" => "t=123,v1=invalid" }

    expect(response).to have_http_status(:bad_request)
    expect(JSON.parse(response.body).dig("error", "code")).to eq(StripeIntegration::ErrorCode::INVALID_WEBHOOK_SIGNATURE)
  end
end
