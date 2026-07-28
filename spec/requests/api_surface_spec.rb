# frozen_string_literal: true

require "swagger_helper"

RSpec.describe "Portal parity API", type: :request do
  let!(:business) do
    Business.create!(
      name: "Swagger Business",
      email: "swagger@example.com",
      sms_sender_name: "SWAGGER",
      password: "SwaggerPassword1!",
      demo_credits: 2,
    )
  end
  let(:Authorization) { "Bearer #{ApiToken.issue(business)}" }
  let(:id) { "0" }
  let(:payload) { {} }

  def self.bearer_header
    security [ bearerAuth: [] ]
  end

  def self.unauthorized_response
    response "401", "Bearer token gerekli veya geçersiz" do
      schema "$ref" => "#/components/schemas/Error"
      example "application/json", :unauthorized,
        SwaggerErrorExample.domain(Auth::Errors.invalid_token)
      let(:Authorization) { "Bearer invalid" }
      run_test!
    end
  end

  def self.rate_limited_response
    response "429", "Business rate limited" do
      schema "$ref" => "#/components/schemas/Error"
      example "application/json", :rate_limited,
        SwaggerErrorExample.domain(RateLimit::Errors.exceeded)
      before { stub_const("ApiRateLimiter::BUSINESS", { limit: 0, period: 1.minute }.freeze) }
      run_test!
    end
  end

  path "/api/v1/auth/register" do
    post "API Business kaydı ve JWT üretimi" do
      tags "Authentication"
      consumes "application/json"
      produces "application/json"
      parameter name: :payload, in: :body, required: true, schema: {
        type: :object,
        required: [ "business" ],
        properties: {
          business: {
            type: :object,
            required: %w[name email sms_sender_name password],
            properties: {
              name: { type: :string }, email: { type: :string, format: :email },
              sms_sender_name: { type: :string },
              password: { type: :string, format: :password, minLength: 8, description: "Büyük harf, rakam ve özel karakter içerir." },
            },
          },
        },
      }
      response "201", "registered" do
        schema "$ref" => "#/components/schemas/ApiAuthentication"
        let(:payload) { { business: { name: "Registered", email: "registered@example.com", sms_sender_name: "REGISTER", password: "Registered1!" } } }
        run_test!
      end
      response "422", "registration validation error" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :weak_password, SwaggerErrorExample.domain(Auth::Errors.password_too_weak)
        let(:payload) { { business: { name: "Registered", email: "registered@example.com", sms_sender_name: "REGISTER", password: "weak" } } }
        run_test!
      end
      response "429", "registration rate limited" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :rate_limited, SwaggerErrorExample.domain(RateLimit::Errors.exceeded)
      end
    end
  end

  path "/api/v1/auth/login" do
    post "API JWT girişi" do
      tags "Authentication"
      consumes "application/json"
      produces "application/json"
      parameter name: :payload, in: :body, required: true, schema: {
        type: :object, required: %w[email password], properties: {
          email: { type: :string, format: :email }, password: { type: :string, format: :password },
        },
      }
      response "200", "authenticated" do
        schema "$ref" => "#/components/schemas/ApiAuthentication"
        let(:payload) { { email: business.email, password: "SwaggerPassword1!" } }
        run_test!
      end
      response "401", "invalid credentials" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :invalid_credentials, SwaggerErrorExample.domain(Auth::Errors.invalid_credentials)
        let(:payload) { { email: business.email, password: "wrong" } }
        run_test!
      end
      response "429", "login rate limited" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :rate_limited, SwaggerErrorExample.domain(RateLimit::Errors.exceeded)
      end
    end
  end

  path "/api/v1/auth/me" do
    get "JWT sahibini döndürür" do
      tags "Authentication"
      produces "application/json"
      bearer_header
      response "200", "current Business" do
        schema type: :object, properties: { business: { type: :object } }, required: [ "business" ]
        run_test!
      end
      unauthorized_response
    end
  end

  path "/api/v1/dashboard" do
    get "Portal dashboard verisi" do
      tags "Dashboard"
      produces "application/json"
      bearer_header
      response "200", "dashboard" do
        schema type: :object, properties: { business: { type: :object }, demo_credits: { type: :integer }, notifications: { type: :array, items: { "$ref" => "#/components/schemas/Notification" } } }
        run_test!
      end
      unauthorized_response
      rate_limited_response
    end
  end

  path "/api/v1/notifications" do
    get "Business bildirimlerini filtreler" do
      tags "Notifications"
      produces "application/json"
      bearer_header
      parameter name: :status, in: :query, type: :string, enum: Notification.statuses.keys, required: false
      parameter name: :phone, in: :query, type: :string, required: false, description: "Telefonun yalnız rakamları; ör. 530555"
      parameter name: :payment_id, in: :query, type: :string, required: false
      parameter name: :event_id, in: :query, type: :string, required: false
      response "200", "masked notification list" do
        schema "$ref" => "#/components/schemas/Notifications"
        let!(:notification) { Notification.create!(business:, stripe_event_id: "evt_api", stripe_payment_intent_id: "pi_api", customer_phone: "+905305551234") }
        run_test!
      end
      response "400", "invalid status" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :invalid_status, SwaggerErrorExample.domain(Auth::Errors.invalid_request)
        let(:status) { "unknown" }
        run_test!
      end
      unauthorized_response
      rate_limited_response
    end
  end

  path "/api/v1/notifications/{id}" do
    get "Tek bir masked notification detayı" do
      tags "Notifications"
      produces "application/json"
      bearer_header
      parameter name: :id, in: :path, type: :integer, required: true
      response "200", "notification detail" do
        schema type: :object, properties: { notification: { "$ref" => "#/components/schemas/Notification" } }
        let!(:notification) { Notification.create!(business:, stripe_event_id: "evt_detail", stripe_payment_intent_id: "pi_detail") }
        let(:id) { notification.id }
        run_test!
      end
      response "404", "notification not in this Business" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :not_found, SwaggerErrorExample.domain(Notifications::Errors.not_found)
        let(:id) { 999_999 }
        run_test!
      end
      unauthorized_response
    end
  end

  path "/api/v1/notifications/waiting-for-credit" do
    get "Kredi bekleyen SMS operasyon verisi" do
      tags "Credit waiting"
      produces "application/json"
      bearer_header
      response "200", "waiting notifications and capacity" do
        schema type: :object, properties: { demo_credits: { type: :integer }, sendable_count: { type: :integer }, queued_count: { type: :integer }, expired_count: { type: :integer }, settings: { type: :object }, notifications: { type: :array, items: { "$ref" => "#/components/schemas/Notification" } } }
        run_test!
      end
      unauthorized_response
    end
  end

  path "/api/v1/notifications/waiting-for-credit/settings" do
    patch "Kredi bekleyen SMS otomasyonunu günceller" do
      tags "Credit waiting"
      consumes "application/json"
      produces "application/json"
      bearer_header
      parameter name: :payload, in: :body, required: true, schema: { type: :object, required: %w[auto_send_credit_waiting_sms credit_waiting_max_age_seconds], properties: { auto_send_credit_waiting_sms: { type: :boolean }, credit_waiting_max_age_seconds: { type: :integer, enum: Notifications::CreditWaiting::MAX_AGE_OPTIONS.values } } }
      response "200", "settings saved" do
        schema type: :object, properties: { settings: { type: :object } }
        let(:payload) { { auto_send_credit_waiting_sms: true, credit_waiting_max_age_seconds: 3600 } }
        run_test!
      end
      response "400", "invalid waiting age" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :invalid_request, SwaggerErrorExample.domain(Auth::Errors.invalid_request)
        let(:payload) { { auto_send_credit_waiting_sms: true, credit_waiting_max_age_seconds: 2 } }
        run_test!
      end
      unauthorized_response
    end
  end

  path "/api/v1/notifications/waiting-for-credit/retry" do
    post "Kredi kapasitesi kadar bekleyen SMS'i kuyruğa alır" do
      tags "Credit waiting"
      produces "application/json"
      bearer_header
      response "200", "retry result" do
        schema type: :object, properties: { queued_count: { type: :integer }, skipped_count: { type: :integer }, remaining_count: { type: :integer }, expired_count: { type: :integer } }
        run_test!
      end
      unauthorized_response
    end
  end

  path "/api/v1/notifications/{id}/retry-credit" do
    post "Tek bekleyen SMS'i kuyruğa alır" do
      tags "Credit waiting"
      produces "application/json"
      bearer_header
      parameter name: :id, in: :path, type: :integer, required: true
      response "200", "retry result" do
        schema type: :object, properties: { queued_count: { type: :integer }, skipped_count: { type: :integer }, remaining_count: { type: :integer }, expired_count: { type: :integer } }
        let!(:notification) do
          Notification.create!(
            business:, stripe_event_id: "evt_waiting", stripe_payment_intent_id: "pi_waiting",
            status: :waiting_for_credit, failure_reason: Notifications::DemoCredit::INSUFFICIENT_REASON,
            customer_phone: "+905305551234", amount_cents: 2500, message_body: "Ödemeniz alındı: 25.00 TRY",
          )
        end
        let(:id) { notification.id }
        run_test!
      end
      unauthorized_response
      response "404", "notification not in this Business" do
        schema "$ref" => "#/components/schemas/Error"
        let(:id) { 999_999 }
        run_test!
      end
    end
  end

  path "/api/v1/credits/demo" do
    post "İki demo kredi ekler" do
      tags "Credits"
      produces "application/json"
      bearer_header
      response "200", "credits added" do
        schema type: :object, properties: { demo_credits: { type: :integer }, added: { type: :integer, example: 2 } }
        run_test!
      end
      unauthorized_response
    end

    delete "Demo kredileri temizler" do
      tags "Credits"
      consumes "application/json"
      produces "application/json"
      bearer_header
      parameter name: :payload, in: :body, required: true, schema: { type: :object, required: [ "confirmation" ], properties: { confirmation: { type: :string, example: "TEMİZLE" } } }
      response "200", "credits removed" do
        schema type: :object, properties: { demo_credits: { type: :integer, example: 0 } }
        let(:payload) { { confirmation: "TEMİZLE" } }
        run_test!
      end
      response "400", "confirmation required" do
        schema "$ref" => "#/components/schemas/Error"
        let(:payload) { { confirmation: "wrong" } }
        run_test!
      end
      unauthorized_response
    end
  end

  path "/api/v1/sms-templates" do
    get "Event bazlı SMS şablonlarını listeler" do
      tags "SMS templates"
      produces "application/json"
      bearer_header
      response "200", "templates" do
        schema type: :object, properties: { sender: { type: :string }, templates: { type: :array, items: { "$ref" => "#/components/schemas/SmsTemplate" } } }
        run_test!
      end
      unauthorized_response
    end

    put "Event bazlı SMS şablonlarını bulk günceller" do
      tags "SMS templates"
      consumes "application/json"
      produces "application/json"
      bearer_header
      parameter name: :payload, in: :body, required: true, schema: { type: :object, required: %w[sender templates], properties: { sender: { type: :string }, templates: { type: :object, additionalProperties: { type: :object, properties: { message: { type: :string, pattern: "\\{tutar\\}" }, active: { type: :boolean } } } } } }
      response "200", "templates updated" do
        schema type: :object, properties: { sender: { type: :string }, templates: { type: :array, items: { "$ref" => "#/components/schemas/SmsTemplate" } } }
        let(:payload) { { sender: "UPDATED", templates: { payment_succeeded: { message: "Ödemeniz alındı: {tutar}", active: true } } } }
        run_test!
      end
      unauthorized_response
    end
  end

  path "/api/v1/stripe/install" do
    get "Stripe App için tek kullanımlık bağlantı kodu üretir" do
      tags "Stripe"
      produces "application/json"
      bearer_header
      response "200", "link code" do
        schema type: :object, properties: { link_code: { type: :string }, expires_at: { type: :string, format: "date-time" }, expires_in: { type: :integer } }
        run_test!
      end
      unauthorized_response
    end
  end

  path "/api/v1/stripe/installation" do
    get "Masked Stripe kurulum durumunu döndürür" do
      tags "Stripe"
      produces "application/json"
      bearer_header
      response "200", "installation" do
        schema type: :object, properties: { installed: { type: :boolean }, stripe_account_id: { type: :string, description: "Masked" }, webhook_endpoint: { type: :string }, api_key_configured: { type: :boolean }, webhook_signing_secret_configured: { type: :boolean } }
        let!(:connection) { StripeConnectionRepository.create!(business:, attributes: { stripe_account_id: "acct_swagger", scope: "restricted_api_key" }) }
        run_test!
      end
      response "404", "installation not found" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :not_found, SwaggerErrorExample.domain(StripeIntegration::Errors.app_installation_not_found)
        run_test!
      end
      unauthorized_response
    end
  end

  path "/api/v1/stripe/credentials" do
    put "Restricted API key ve webhook signing secret kaydeder" do
      tags "Stripe"
      consumes "application/json"
      produces "application/json"
      bearer_header
      parameter name: :payload, in: :body, required: true, schema: { type: :object, properties: { stripe_api_key: { type: :string, format: :password, writeOnly: true }, webhook_signing_secret: { type: :string, format: :password, writeOnly: true } } }
      response "200", "credentials saved without plaintext echo" do
        schema type: :object, properties: { configured: { type: :boolean }, stripe_account_id: { type: :string }, scope: { type: :string } }
        let!(:connection) { StripeConnectionRepository.create!(business:, attributes: { stripe_account_id: "acct_credentials", scope: "restricted_api_key" }) }
        let(:payload) { { webhook_signing_secret: "whsec_swagger" } }
        run_test!
      end
      response "400", "missing credentials" do
        schema "$ref" => "#/components/schemas/Error"
        let(:payload) { {} }
        run_test!
      end
      unauthorized_response
    end
  end

  path "/api/v1/stripe/integration" do
    delete "Sadece mevcut Business'ın Stripe entegrasyonunu temizler" do
      tags "Stripe"
      consumes "application/json"
      bearer_header
      parameter name: :payload, in: :body, required: true, schema: { type: :object, required: [ "confirmation" ], properties: { confirmation: { type: :string, example: "TEMİZLE" } } }
      response "204", "integration removed" do
        let!(:connection) { StripeConnectionRepository.create!(business:, attributes: { stripe_account_id: "acct_cleanup" }) }
        let(:payload) { { confirmation: "TEMİZLE" } }
        run_test!
      end
      response "400", "confirmation required" do
        schema "$ref" => "#/components/schemas/Error"
        let(:payload) { { confirmation: "wrong" } }
        run_test!
      end
      unauthorized_response
    end
  end

  path "/api/v1/checkout-sessions" do
    post "Demo Stripe Checkout oluşturur" do
      tags "Checkout"
      consumes "application/json"
      produces "application/json"
      bearer_header
      parameter name: :payload, in: :body, required: true, schema: { type: :object, required: [ "checkout_session" ], properties: { checkout_session: { type: :object, required: [ "amount_cents" ], properties: { amount_cents: { type: :integer, minimum: StripeIntegration::Checkout::MINIMUM_AMOUNT_CENTS } } } } }
      response "201", "checkout created" do
        schema type: :object, properties: { checkout_session: { type: :object, properties: { id: { type: :string }, url: { type: :string } } } }
        let!(:connection) { StripeConnectionRepository.create!(business:, attributes: { stripe_account_id: "acct_checkout", api_key: "rk_test_swagger" }) }
        let(:payload) { { checkout_session: { amount_cents: 2500 } } }
        before { allow(Stripe::Checkout::Session).to receive(:create).and_return(double(id: "cs_swagger", url: "https://checkout.stripe.test")) }
        run_test!
      end
      unauthorized_response
      response "422", "Stripe credential or amount validation error" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :minimum_amount, SwaggerErrorExample.domain(StripeIntegration::Errors.checkout_amount_below_minimum)
      end
    end
  end

  path "/api/v1/webhook-deliveries" do
    get "Business webhook teslimatlarını listeler" do
      tags "Webhook deliveries"
      produces "application/json"
      bearer_header
      response "200", "redacted delivery list" do
        schema type: :object, properties: { webhook_deliveries: { type: :array, items: { type: :object } } }
        let!(:connection) { StripeConnectionRepository.create!(business:, attributes: { stripe_account_id: "acct_deliveries" }) }
        let!(:delivery) { StripeWebhookDeliveryRepository.create!(connection:, attributes: { stripe_event_id: "evt_delivery", event_type: "checkout.session.completed", raw_payload: "{}", status: :processed }) }
        run_test!
      end
      unauthorized_response
    end
  end

  path "/api/v1/webhook-deliveries/{id}" do
    get "PII'siz tek webhook teslimat detayı" do
      tags "Webhook deliveries"
      produces "application/json"
      bearer_header
      parameter name: :id, in: :path, type: :integer, required: true
      response "200", "redacted delivery detail" do
        schema type: :object, properties: { webhook_delivery: { type: :object } }
        let!(:connection) { StripeConnectionRepository.create!(business:, attributes: { stripe_account_id: "acct_delivery_detail" }) }
        let!(:delivery) { StripeWebhookDeliveryRepository.create!(connection:, attributes: { stripe_event_id: "evt_delivery_detail", event_type: "checkout.session.completed", raw_payload: '{"phone":"[REDACTED]"}', status: :processed }) }
        let(:id) { delivery.id }
        run_test!
      end
      unauthorized_response
      response "404", "delivery not in this Business" do
        schema "$ref" => "#/components/schemas/Error"
        let(:id) { 999_999 }
        run_test!
      end
    end
  end
end
