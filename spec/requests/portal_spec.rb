# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Verimor portal", type: :request do
  it "redirects unauthenticated visitors to login" do
    get "/"

    expect(response).to redirect_to("/login")
  end

  it "keeps password confirmation client-only" do
    get "/register"

    expect(response).to have_http_status(:ok)
    expect(response.body).to include('id="registration-password-confirmation"')
    expect(response.body).not_to include('name="password_confirmation"')
  end

  it "registers a Business and opens the dashboard" do
    expect {
      post "/register", params: {
        name: "Portal Biz",
        email: "owner@example.com",
        password: "Password123!",
        sms_sender_name: "PORTAL",
      }
    }.to change(Business, :count).by(1)

    expect(response).to redirect_to("/")
    business = Business.find_by!(email: "owner@example.com")
    expect(business.authenticate("Password123!")).to be_truthy
    expect(business.sms_templates.payment_succeeded).to exist
  end

  it "rejects a duplicate email with a clear account-already-registered message" do
    Business.create!(name: "Existing", email: "owner@example.com", password: "password123")

    expect {
      post "/register", params: {
        name: "Other",
        email: "OWNER@example.com",
        sms_sender_name: "OTHER",
        password: "Password123!",
      }
    }.not_to change(Business, :count)

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("Bu email ile kayıtlı bir hesap zaten var.")
    expect(response.body).not_to include("owner@example.com")
  end

  it "shows a specific password error and preserves safe registration fields" do
    post "/register", params: {
      name: "Weak Portal Biz",
      email: "weak-portal@example.com",
      sms_sender_name: "WEAK",
      password: "password123",
    }

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("Şifre en az 8 karakter olmalı")
    expect(response.body).to include("Weak Portal Biz", "weak-portal@example.com", "WEAK")
    expect(response.body).not_to include("password123")
  end

  it "logs in with email and password and rejects an invalid password generically" do
    Business.create!(name: "Login Biz", email: "login@example.com", password: "password123")

    post "/login", params: { email: "login@example.com", password: "password123" }
    expect(response).to redirect_to("/")

    delete "/logout"
    expect(response).to redirect_to("/login")

    post "/login", params: { email: "login@example.com", password: "wrongpass" }
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("Email veya şifre hatalı.")
    expect(response.body).not_to include("login@example.com")
  end

  it "supports browser POST logout" do
    business = Business.create!(name: "Post Logout Biz", email: "post-logout@example.com", password: "password123")
    post "/login", params: { email: business.email, password: "password123" }

    post "/logout"

    expect(response).to redirect_to("/login")
  end

  it "shows only the logged-in Business notifications" do
    business = Business.create!(name: "Dashboard Biz", email: "dashboard@example.com", password: "password123")
    other_business = Business.create!(name: "Other Dashboard Biz", email: "other-dashboard@example.com", password: "password123")
    Notification.create!(business:, stripe_event_id: "evt_own", stripe_payment_intent_id: "pi_own")
    Notification.create!(business: other_business, stripe_event_id: "evt_other", stripe_payment_intent_id: "pi_other")

    post "/login", params: { email: "dashboard@example.com", password: "password123" }
    get "/"

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("pi_own")
    expect(response.body).not_to include("pi_other")
    expect(response.body).to include("Bekleyen bildirimler var", "Bildirimleri görüntüle")
  end

  it "searches notifications by phone and payment ID within the current Business" do
    business = Business.create!(name: "Search Portal Biz", email: "search@example.com", password: "password123")
    other_business = Business.create!(name: "Other Search Portal Biz", email: "other-search@example.com", password: "password123")
    own = Notification.create!(
      business:, stripe_event_id: "evt_search_portal", stripe_payment_intent_id: "pi_search_portal",
      customer_phone: "+905305551111", amount_cents: 1250, message_body: "Message", status: :sent,
    )
    Notification.create!(
      business: other_business, stripe_event_id: "evt_search_hidden", stripe_payment_intent_id: "pi_search_hidden",
      customer_phone: "+905305559999", amount_cents: 1250, message_body: "Hidden", status: :sent,
    )

    post "/login", params: { email: business.email, password: "password123" }
    get "/notifications", params: { phone: "530555", payment_id: "pi_search_portal" }

    expect(response).to have_http_status(:ok)
    expect(response.body).to include(own.stripe_payment_intent_id)
    expect(response.body).not_to include("pi_search_hidden")
  end

  it "shows notification details and prevents cross-tenant details" do
    business = Business.create!(name: "Detail Portal Biz", email: "detail@example.com", password: "password123")
    other_business = Business.create!(name: "Other Detail Portal Biz", email: "other-detail@example.com", password: "password123")
    own = Notification.create!(business:, stripe_event_id: "evt_detail_portal", stripe_payment_intent_id: "pi_detail_portal", customer_phone: "+905305551111", amount_cents: 1250, message_body: "Detail", status: :sent)
    hidden = Notification.create!(business: other_business, stripe_event_id: "evt_hidden_detail", stripe_payment_intent_id: "pi_hidden_detail")

    post "/login", params: { email: business.email, password: "password123" }
    get "/notifications/#{own.id}"
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("evt_detail_portal", "pi_detail_portal", "Detail")

    get "/notifications/#{hidden.id}"
    expect(response).to have_http_status(:not_found)
    expect(response.body).to include("Kayıt bulunamadı")
  end

  it "adds two demo credits from the dashboard" do
    business = Business.create!(name: "Credit Portal Biz", email: "credit@example.com", password: "password123")
    post "/login", params: { email: business.email, password: "password123" }

    expect { post "/credits/demo" }.to change { business.reload.demo_credits }.by(2)
    expect(response).to redirect_to("/")
  end

  it "keeps the portal credit grant capped at two credits" do
    business = Business.create!(name: "Quick Credit Portal Biz", email: "quick-credit@example.com", password: "password123")
    post "/login", params: { email: business.email, password: "password123" }

    expect { post "/credits/demo", params: { amount: 100 } }.to change { business.reload.demo_credits }.by(2)
    expect(response).to redirect_to("/")
  end

  it "clears demo credits without deleting notification history" do
    business = Business.create!(name: "Clear Credit Portal Biz", email: "clear-credit@example.com", password: "password123", demo_credits: 2)
    notification = Notification.create!(business:, stripe_event_id: "evt_clear_credit", stripe_payment_intent_id: "pi_clear_credit")
    post "/login", params: { email: business.email, password: "password123" }

    expect { post "/credits/demo/reset", params: { confirmation: "TEMİZLE" } }.to change { business.reload.demo_credits }.to(0)
    expect(Notification.find(notification.id)).to be_present
    expect(response).to redirect_to("/")
  end

  it "keeps the legacy delete credit reset route working" do
    business = Business.create!(name: "Legacy Clear Credit Biz", email: "legacy-clear-credit@example.com", password: "password123", demo_credits: 2)
    post "/login", params: { email: business.email, password: "password123" }

    expect { delete "/credits/demo", params: { confirmation: "TEMİZLE" } }.to change { business.reload.demo_credits }.to(0)
    expect(response).to redirect_to("/")
  end

  it "does not clear demo credits without confirmation" do
    business = Business.create!(name: "Credit Confirmation Biz", email: "credit-confirmation@example.com", password: "password123", demo_credits: 2)
    post "/login", params: { email: business.email, password: "password123" }

    post "/credits/demo/reset", params: { confirmation: "NO" }

    expect(business.reload.demo_credits).to eq(2)
    expect(response).to redirect_to("/")
    expect(flash[:alert]).to include("TEMİZLE")
  end

  it "shows the integration action and then the management action" do
    business = Business.create!(name: "Integration Biz", email: "integration@example.com", password: "password123")
    post "/login", params: { email: "integration@example.com", password: "password123" }
    get "/"
    expect(response.body).to include("Stripe’ı entegre et")

    business.create_stripe_connection!(stripe_account_id: "acct_portal", scope: "restricted_api_key")
    get "/"
    expect(response.body).to include("Entegrasyonu yönet")
    expect(response.body).to include("acct_...rtal")
    expect(response.body).not_to include("encrypted")
  end

  it "starts platform installation with a one-time link code" do
    Business.create!(name: "Stripe Install Biz", email: "install@example.com", password: "password123")
    post "/login", params: { email: "install@example.com", password: "password123" }

    get "/stripe/install"

    expect(response).to have_http_status(:ok)
    expect(response.body).to match(/\b\d{6}\b/)
    expect(StripeAppLinkCode.count).to eq(1)
  end

  it "keeps the first-SMS onboarding step complete when the sent record is older than the dashboard limit" do
    business = Business.create!(name: "Onboarding History Biz", email: "onboarding-history@example.com", password: "password123")
    business.notifications.create!(
      stripe_event_id: "evt_old_sent",
      stripe_payment_intent_id: "pi_old_sent",
      customer_phone: "+905305551111",
      amount_cents: 2500,
      currency: "TRY",
      message_body: "Gönderildi",
      status: :sent,
      created_at: 2.days.ago,
    )
    20.times do |index|
      business.notifications.create!(
        stripe_event_id: "evt_recent_#{index}",
        stripe_payment_intent_id: "pi_recent_#{index}",
        status: :pending,
        created_at: index.minutes.ago,
      )
    end
    post "/login", params: { email: business.email, password: "password123" }

    get "/"

    expect(response.body).to match(/İlk SMS teslim edildi.*?Tamamlandı/m)
  end

  it "limits repeated login attempts by IP" do
    stub_const("ApiRateLimiter::SESSION_LOGIN", { limit: 1, period: 1.minute }.freeze)
    2.times { post "/login", params: { email: "missing@example.com", password: "wrongpass" } }

    expect(response).to have_http_status(:too_many_requests)
    expect(response.headers["Retry-After"]).to be_present
  end

  it "shows only the current Business webhook deliveries" do
    business = Business.create!(name: "Webhook Portal Biz", email: "webhooks@example.com", password: "password123")
    other_business = Business.create!(name: "Other Webhook Biz", email: "other-webhooks@example.com", password: "password123")
    business.create_stripe_connection!(stripe_account_id: "acct_portal_webhooks", scope: "restricted_api_key")
    other_business.create_stripe_connection!(stripe_account_id: "acct_other_webhooks", scope: "restricted_api_key")
    StripeWebhookDelivery.create!(
      business:, raw_payload: "{}", stripe_account_id: "acct_portal_webhooks", stripe_event_id: "evt_visible",
      event_type: "checkout.session.completed", status: :processed,
    )
    StripeWebhookDelivery.create!(
      business: other_business, raw_payload: "{}", stripe_account_id: "acct_other_webhooks", stripe_event_id: "evt_hidden",
      event_type: "checkout.session.completed", status: :processed,
    )

    post "/login", params: { email: business.email, password: "password123" }
    get "/webhooks"

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("evt_visible")
    expect(response.body).not_to include("evt_hidden")
  end

  it "shows a sanitized webhook delivery detail only for the current Business" do
    business = Business.create!(name: "Webhook Detail Biz", email: "webhook-detail@example.com", password: "password123")
    connection = business.create_stripe_connection!(stripe_account_id: "acct_webhook_detail", scope: "restricted_api_key")
    delivery = StripeWebhookDelivery.create!(
      business:,
      raw_payload: { type: "checkout.session.completed", customer_phone: "+905305551111", email: "secret@example.com" }.to_json,
      stripe_account_id: connection.stripe_account_id, stripe_event_id: "evt_detail_webhook",
      event_type: "checkout.session.completed", status: :processed,
    )

    post "/login", params: { email: business.email, password: "password123" }
    get "/webhooks/#{delivery.id}"

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("evt_detail_webhook", "[REDACTED]")
    expect(response.body).not_to include("+905305551111", "secret@example.com")
  end

  it "updates the payment SMS template from the portal" do
    business = Business.create!(name: "Template Portal Biz", email: "template@example.com", password: "password123")
    post "/login", params: { email: business.email, password: "password123" }

    put "/sms-template", params: { sender: "NEWTEST", message: "Ödeme: {tutar}" }

    expect(response).to redirect_to("/sms-template")
    expect(business.reload.sms_sender_name).to eq("NEWTEST")
    expect(business.sms_templates.find_by(event_type: :payment_succeeded).body).to eq("Ödeme: {tutar}")
  end

  it "accepts POST updates for SMS templates for backwards compatibility" do
    business = Business.create!(name: "Template Post Biz", email: "template-post@example.com", password: "password123")
    post "/login", params: { email: business.email, password: "password123" }

    post "/sms-template", params: { sender: "POSTTEST", message: "Ödeme: {tutar}" }

    expect(response).to redirect_to("/sms-template")
    expect(business.reload.sms_sender_name).to eq("POSTTEST")
    expect(business.sms_templates.payment_succeeded.first.body).to eq("Ödeme: {tutar}")
  end

  it "keeps CSRF verification on portal template mutations" do
    callbacks = Portal::SmsTemplatesController._process_action_callbacks.map(&:filter)

    expect(callbacks).to include(:verify_authenticity_token)
  end

  it "rejects malformed webhook template parameters as a validation error" do
    business = Business.create!(name: "Malformed Template Biz", email: "malformed-template@example.com", password: "password123")
    post "/login", params: { email: business.email, password: "password123" }

    post "/webhooks/templates", params: { sender: "BROKEN", templates: { payment_succeeded: "not-a-hash" } }

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("The submitted data is invalid")
  end

  it "can enable or disable each webhook SMS template" do
    business = Business.create!(name: "Event Template Portal Biz", email: "event-template@example.com", password: "password123")
    post "/login", params: { email: business.email, password: "password123" }

    params = { sender: "EVENT", templates: {} }
    SmsTemplate::EVENT_TYPES.each_key do |event_type|
      params[:templates][event_type] = {
        message: "#{event_type}: {tutar}",
        active: event_type == :payment_succeeded ? "1" : "0",
      }
    end
    put "/sms-template", params: params

    expect(response).to redirect_to("/sms-template")
    expect(business.reload.sms_templates.payment_succeeded.first).to be_active
    expect(business.sms_templates.payment_failed.first).not_to be_active
  end

  it "updates webhook event switches from the webhook screen" do
    business = Business.create!(name: "Webhook Switch Biz", email: "webhook-switch@example.com", password: "password123")
    post "/login", params: { email: business.email, password: "password123" }

    put "/webhooks/templates", params: {
      sender: "WEBHOOK",
      templates: {
        payment_succeeded: { message: "Ödeme: {tutar}", active: "0" },
        checkout_expired: { message: "Süre doldu: {tutar}", active: "1" },
        payment_failed: { message: "Başarısız: {tutar}", active: "0" },
        payment_refunded: { message: "İade: {tutar}", active: "1" },
      },
    }

    expect(response).to redirect_to("/webhooks")
    expect(business.reload.sms_templates.payment_succeeded.first).not_to be_active
    expect(business.sms_templates.checkout_expired.first).to be_active
    expect(business.sms_templates.payment_refunded.first).to be_active
  end

  it "keeps webhook template changes scoped to the logged-in Business" do
    business = Business.create!(name: "Scoped Webhook Biz", email: "scoped-webhook@example.com", password: "password123")
    other_business = Business.create!(name: "Other Scoped Webhook Biz", email: "other-scoped-webhook@example.com", password: "password123")
    other_template = other_business.sms_templates.payment_failed.first

    post "/login", params: { email: business.email, password: "password123" }
    post "/webhooks/templates", params: {
      sender: "SCOPED",
      templates: {
        payment_succeeded: { message: "Kendi: {tutar}", active: "0" },
      },
    }

    expect(response).to redirect_to("/webhooks")
    expect(business.reload.sms_templates.payment_succeeded.first).not_to be_active
    expect(other_template.reload).to be_active
    expect(other_template.body).to eq(SmsTemplate.default_body_for(:payment_failed))
  end

  it "shows the supported webhook catalog and a zero-credit warning" do
    business = Business.create!(name: "Webhook Catalog Biz", email: "webhook-catalog@example.com", password: "password123")
    post "/login", params: { email: business.email, password: "password123" }

    get "/webhooks"

    expect(response.body).to include(
      "checkout.session.completed",
      "checkout.session.expired",
      "payment_intent.payment_failed",
      "charge.refunded",
      "account.application.deauthorized",
      "payment_intent.succeeded",
      "Demo krediniz bulunmamaktadır.",
      "+2 demo kredi ekle",
    )
    expect(response.body).not_to include("+100 demo kredi ekle")
  end

  it "removes the zero-credit warning after demo credits are added" do
    business = Business.create!(name: "Credit Warning Biz", email: "credit-warning@example.com", password: "password123")
    post "/login", params: { email: business.email, password: "password123" }

    post "/credits/demo"
    get "/notifications"

    expect(response.body).not_to include("Demo krediniz bulunmamaktadır.")
  end

  it "creates a demo Checkout Session from the portal" do
    business = Business.create!(name: "Checkout Portal Biz", email: "checkout-portal@example.com", password: "password123")
    business.create_stripe_connection!(stripe_account_id: "acct_checkout_portal", scope: "restricted_api_key", api_key: "rk_test_checkout_portal")
    session = Struct.new(:url).new("https://checkout.stripe.test/session")
    allow(Stripe::Checkout::Session).to receive(:create).and_return(session)

    post "/login", params: { email: business.email, password: "password123" }
    post "/checkout-sessions", params: { amount_cents: 2500 }

    expect(response).to redirect_to(session.url)
    expect(Stripe::Checkout::Session).to have_received(:create).with(
      anything,
      hash_including(api_key: "rk_test_checkout_portal"),
    )
  end

  it "verifies and saves a restricted key without rendering it" do
    business = Business.create!(name: "Key Portal Biz", email: "key-portal@example.com", password: "password123")
    business.create_stripe_connection!(stripe_account_id: "acct_key_portal", scope: "restricted_api_key")
    account = Struct.new(:id).new("acct_key_portal")
    accounts = instance_double("StripeAccounts", retrieve_current: account)
    v1 = instance_double("StripeV1", accounts:)
    client = instance_double(Stripe::StripeClient, v1:)
    allow(Stripe::StripeClient).to receive(:new).with("rk_test_portal").and_return(client)

    post "/login", params: { email: business.email, password: "password123" }
    put "/stripe/api-key", params: { stripe_api_key: "rk_test_portal" }

    expect(response).to redirect_to("/stripe/installation")
    expect(business.reload.stripe_connection).to have_attributes(scope: "restricted_api_key", api_key: "rk_test_portal")
    expect(response.body).not_to include("rk_test_portal")
  end

  it "saves API key and webhook secret through one credential form" do
    business = Business.create!(name: "Combined Credentials Biz", email: "combined@example.com", password: "password123")
    connection = business.create_stripe_connection!(stripe_account_id: "acct_combined", scope: "restricted_api_key")
    account = Struct.new(:id).new("acct_combined")
    accounts = instance_double("StripeAccounts", retrieve_current: account)
    v1 = instance_double("StripeV1", accounts:)
    client = instance_double(Stripe::StripeClient, v1:)
    allow(Stripe::StripeClient).to receive(:new).with("rk_test_combined").and_return(client)

    post "/login", params: { email: business.email, password: "password123" }
    post "/stripe/credentials", params: {
      stripe_api_key: "rk_test_combined",
      webhook_signing_secret: "whsec_combined",
    }

    expect(response).to redirect_to("/stripe/installation")
    expect(connection.reload).to have_attributes(api_key: "rk_test_combined", webhook_signing_secret: "whsec_combined")
  end

  it "cleans only the current Business Stripe integration" do
    business = Business.create!(name: "Cleanup Biz", email: "cleanup@example.com", password: "password123")
    other_business = Business.create!(name: "Other Cleanup Biz", email: "other-cleanup@example.com", password: "password123")
    connection = business.create_stripe_connection!(stripe_account_id: "acct_cleanup", scope: "restricted_api_key", api_key: "rk_test_cleanup", webhook_signing_secret: "whsec_cleanup")
    other_connection = other_business.create_stripe_connection!(stripe_account_id: "acct_other_cleanup", scope: "restricted_api_key")
    StripeWebhookDelivery.create!(business:, stripe_account_id: connection.stripe_account_id, raw_payload: "{}", stripe_event_id: "evt_cleanup")
    StripeWebhookDelivery.create!(business: other_business, stripe_account_id: other_connection.stripe_account_id, raw_payload: "{}", stripe_event_id: "evt_other_cleanup")
    StripeAppLinkCode.create!(business:, token_digest: StripeAppLinkCode.digest("123456"), expires_at: 10.minutes.from_now)
    Notification.create!(business:, stripe_event_id: "evt_kept", stripe_payment_intent_id: "pi_kept")

    post "/login", params: { email: business.email, password: "password123" }
    delete "/stripe/integration", params: { confirmation: "TEMİZLE" }

    expect(response).to redirect_to("/stripe/install")
    expect(business.reload.stripe_connection).to be_nil
    expect(StripeWebhookDelivery.exists?(stripe_event_id: "evt_cleanup")).to be(false)
    expect(StripeWebhookDelivery.exists?(stripe_event_id: "evt_other_cleanup")).to be(true)
    expect(StripeAppLinkCode.exists?(business_id: business.id)).to be(false)
    expect(Notification.exists?(stripe_event_id: "evt_kept")).to be(true)
  end

  it "does not clean the integration without the confirmation word" do
    business = Business.create!(name: "Confirmation Biz", email: "confirmation@example.com", password: "password123")
    business.create_stripe_connection!(stripe_account_id: "acct_confirmation", scope: "restricted_api_key")
    post "/login", params: { email: business.email, password: "password123" }

    delete "/stripe/integration", params: { confirmation: "NO" }

    expect(response).to redirect_to("/stripe/installation")
    expect(business.reload.stripe_connection).to be_present
    expect(response.body).not_to include("Stripe entegrasyonu temizlendi")
  end

  it "cleans the integration through the browser-compatible POST route" do
    business = Business.create!(name: "Post Cleanup Biz", email: "post-cleanup@example.com", password: "password123")
    business.create_stripe_connection!(stripe_account_id: "acct_post_cleanup", scope: "restricted_api_key")
    post "/login", params: { email: business.email, password: "password123" }

    post "/stripe/integration", params: { confirmation: "TEMİZLE" }

    expect(response).to redirect_to("/stripe/install")
    expect(business.reload.stripe_connection).to be_nil
  end

  it "opens the restricted API key page directly" do
    business = Business.create!(name: "Key Page Biz", email: "key-page@example.com", password: "password123")
    business.create_stripe_connection!(stripe_account_id: "acct_key_page", scope: "restricted_api_key")

    post "/login", params: { email: business.email, password: "password123" }
    get "/stripe/api-key"

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Stripe Restricted API Key", "Restricted API Key")
  end

  it "shows a Business-specific webhook URL and stores its signing secret" do
    business = Business.create!(name: "Webhook Config Biz", email: "webhook-config@example.com", password: "password123")
    connection = business.create_stripe_connection!(stripe_account_id: "acct_webhook_config", scope: "restricted_api_key")

    post "/login", params: { email: business.email, password: "password123" }
    get "/stripe/installation"

    expect(response.body).to include("/api/v1/stripe/webhooks/#{connection.webhook_public_id}")

    post "/stripe/webhook", params: { webhook_signing_secret: "whsec_configured" }

    expect(response).to redirect_to("/stripe/installation")
    expect(connection.reload.webhook_signing_secret).to eq("whsec_configured")
    expect(response.body).not_to include("whsec_configured")
  end

  it "shows automatic retry status after adding credits" do
    business = Business.create!(name: "Waiting Prompt Biz", email: "waiting-prompt@example.com", password: "password123")
    business.notifications.create!(
      stripe_event_id: "evt_waiting_prompt",
      stripe_event_type: Stripe::EventType::CHECKOUT_SESSION_COMPLETED,
      stripe_resource_id: "cs_waiting_prompt",
      stripe_payment_intent_id: "pi_waiting_prompt",
      customer_phone: "+905305551111",
      amount_cents: 1250,
      currency: "TRY",
      sender: business.sms_sender_name,
      message_body: "Ödeme: 12.50 TRY",
      status: :waiting_for_credit,
      failure_reason: Notifications::DemoCredit::INSUFFICIENT_REASON,
    )

    post "/login", params: { email: business.email, password: "password123" }
    post "/credits/demo"
    get "/"

    expect(response.body).to include("2 demo kredi eklendi.", "Otomatik gönderim kapalı.", "manuel retry")
  end

  it "queues a single waiting notification and keeps retry tenant-scoped" do
    business = Business.create!(name: "Waiting Retry Biz", email: "waiting-retry@example.com", password: "password123", demo_credits: 1)
    other_business = Business.create!(name: "Other Waiting Retry Biz", email: "other-waiting-retry@example.com", password: "password123")
    notification = business.notifications.create!(
      stripe_event_id: "evt_waiting_retry",
      stripe_event_type: Stripe::EventType::CHECKOUT_SESSION_COMPLETED,
      stripe_resource_id: "cs_waiting_retry",
      stripe_payment_intent_id: "pi_waiting_retry",
      customer_phone: "+905305551111",
      amount_cents: 1250,
      currency: "TRY",
      sender: business.sms_sender_name,
      message_body: "Ödeme: 12.50 TRY",
      status: :waiting_for_credit,
      failure_reason: Notifications::DemoCredit::INSUFFICIENT_REASON,
    )
    hidden = other_business.notifications.create!(
      stripe_event_id: "evt_hidden_waiting_retry",
      stripe_event_type: Stripe::EventType::CHECKOUT_SESSION_COMPLETED,
      stripe_resource_id: "cs_hidden_waiting_retry",
      stripe_payment_intent_id: "pi_hidden_waiting_retry",
      customer_phone: "+905305551112",
      amount_cents: 1250,
      currency: "TRY",
      sender: other_business.sms_sender_name,
      message_body: "Ödeme: 12.50 TRY",
      status: :waiting_for_credit,
      failure_reason: Notifications::DemoCredit::INSUFFICIENT_REASON,
    )

    post "/login", params: { email: business.email, password: "password123" }
    post "/notifications/#{notification.id}/retry-credit"

    expect(response).to redirect_to("/notifications/waiting-for-credit")
    expect(notification.reload).to be_waiting_for_credit
    expect(SendSmsJob.jobs.map { |job| job["args"] }).to eq([[ business.id, notification.id ]])

    post "/notifications/#{hidden.id}/retry-credit"
    expect(response).to have_http_status(:not_found)
    expect(hidden.reload).to be_waiting_for_credit
  end

  it "shows waiting notifications when the credit status filter is selected" do
    business = Business.create!(name: "Waiting Filter Biz", email: "waiting-filter@example.com", password: "password123")
    waiting = business.notifications.create!(
      stripe_event_id: "evt_waiting_filter",
      stripe_event_type: Stripe::EventType::CHECKOUT_SESSION_COMPLETED,
      stripe_resource_id: "cs_waiting_filter",
      stripe_payment_intent_id: "pi_waiting_filter",
      customer_phone: "+905305551111",
      amount_cents: 1250,
      currency: "TRY",
      sender: business.sms_sender_name,
      message_body: "Ödeme: 12.50 TRY",
      status: :waiting_for_credit,
      failure_reason: Notifications::DemoCredit::INSUFFICIENT_REASON,
    )

    post "/login", params: { email: business.email, password: "password123" }
    get "/notifications", params: { status: "waiting_for_credit" }

    expect(response).to redirect_to("/notifications/waiting-for-credit")

    get "/notifications/waiting-for-credit"
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Kredi bekleyen SMS", waiting.stripe_payment_intent_id, "Kredi kadarını kuyruğa al")
  end

  it "updates credit waiting settings only for the logged-in Business" do
    business = Business.create!(name: "Credit Settings Biz", email: "credit-settings@example.com", password: "password123")
    other_business = Business.create!(name: "Other Credit Settings Biz", email: "other-credit-settings@example.com", password: "password123")

    post "/login", params: { email: business.email, password: "password123" }
    patch "/notifications/waiting-for-credit/settings", params: {
      auto_send_credit_waiting_sms: "1",
      credit_waiting_max_age_seconds: 6.hours.to_i,
    }

    expect(response).to redirect_to("/notifications/waiting-for-credit")
    expect(business.reload).to have_attributes(
      auto_send_credit_waiting_sms: true,
      credit_waiting_max_age_seconds: 6.hours.to_i,
    )
    expect(other_business.reload.auto_send_credit_waiting_sms).to be(false)
  end

  it "keeps the dedicated waiting page tenant-scoped" do
    business = Business.create!(name: "Waiting Page Biz", email: "waiting-page@example.com", password: "password123")
    other_business = Business.create!(name: "Other Waiting Page Biz", email: "other-waiting-page@example.com", password: "password123")
    own = waiting_notification_for_portal(business, "own")
    hidden = waiting_notification_for_portal(other_business, "hidden")

    post "/login", params: { email: business.email, password: "password123" }
    get "/notifications/waiting-for-credit"

    expect(response.body).to include(own.stripe_payment_intent_id)
    expect(response.body).not_to include(hidden.stripe_payment_intent_id)
  end

  def waiting_notification_for_portal(business, suffix)
    business.notifications.create!(
      stripe_event_id: "evt_waiting_page_#{suffix}",
      stripe_event_type: Stripe::EventType::CHECKOUT_SESSION_COMPLETED,
      stripe_resource_id: "cs_waiting_page_#{suffix}",
      stripe_payment_intent_id: "pi_waiting_page_#{suffix}",
      customer_phone: "+905305551111",
      amount_cents: 1250,
      currency: "TRY",
      sender: business.sms_sender_name,
      message_body: "Ödeme: 12.50 TRY",
      status: :waiting_for_credit,
      failure_reason: Notifications::DemoCredit::INSUFFICIENT_REASON,
    )
  end
end
