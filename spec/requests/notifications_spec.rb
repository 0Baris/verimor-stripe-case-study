# frozen_string_literal: true

require "swagger_helper"

RSpec.describe "Notifications", type: :request do
  let!(:business) { Business.create!(name: "Notifications Biz", sms_sender_name: "NOTIFY") }
  let!(:oauth_application) do
    business.create_oauth_application!(
      name: "Notifications Biz API client",
      redirect_uri: "urn:ietf:wg:oauth:2.0:oob",
      scopes: "api",
    )
  end
  let!(:access_token) do
    Doorkeeper::AccessToken.create!(application: oauth_application, scopes: "api", expires_in: 1.hour)
  end

  path "/api/v1/notifications" do
    get "List the current Business notifications" do
      tags "Notifications"
      produces "application/json"
      security [ bearerAuth: [] ]
      parameter name: :status, in: :query, type: :string, required: false,
                enum: Notification.statuses.keys,
                description: "Optional notification status filter"

      response "200", "notifications for the current Business" do
        schema "$ref" => "#/components/schemas/Notifications"
        let(:Authorization) { "Bearer #{access_token.token}" }
        let!(:own_notification) do
          Notification.create!(business:, stripe_event_id: "evt_own", stripe_payment_intent_id: "pi_own")
        end
        let!(:sent_notification) do
          Notification.create!(
            business:, stripe_event_id: "evt_sent", stripe_payment_intent_id: "pi_sent",
            customer_phone: "+905551112233", amount_cents: 1250, message_body: "Sent", status: :sent,
            sender: "NOTIFY", sent_at: Time.current,
          )
        end
        let!(:other_notification) do
          other_business = Business.create!(name: "Other Biz", sms_sender_name: "OTHER")
          Notification.create!(business: other_business, stripe_event_id: "evt_other", stripe_payment_intent_id: "pi_other")
        end

        run_test! do |response|
          notification_ids = response.parsed_body.fetch("notifications").map { |notification| notification.fetch("id") }
          expect(notification_ids).to contain_exactly(own_notification.id, sent_notification.id)
          expect(response.parsed_body.fetch("notifications").first).to include("status", "sent_at", "failure_reason", "attempts")
        end
      end

      response "200", "notifications filtered by status" do
        schema "$ref" => "#/components/schemas/Notifications"
        let(:Authorization) { "Bearer #{access_token.token}" }
        let(:status) { "pending" }
        let!(:pending_notification) do
          Notification.create!(business:, stripe_event_id: "evt_pending", stripe_payment_intent_id: "pi_pending")
        end
        let!(:sent_notification) do
          Notification.create!(
            business:, stripe_event_id: "evt_sent_filter", stripe_payment_intent_id: "pi_sent_filter",
            customer_phone: "+905551112233", amount_cents: 1250, message_body: "Sent", status: :sent,
            sender: "NOTIFY", sent_at: Time.current,
          )
        end

        run_test! do |response|
          expect(response.parsed_body.fetch("notifications").map { |notification| notification.fetch("id") }).to contain_exactly(pending_notification.id)
        end
      end

      response "400", "invalid status filter" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :invalid_request,
          SwaggerErrorExample.domain(Auth::Errors.invalid_request, details: { parameter: "status" })
        let(:Authorization) { "Bearer #{access_token.token}" }
        let(:status) { "unknown" }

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
  end

  path "/api/v1/notifications/{id}" do
    get "Get one notification with delivery details" do
      tags "Notifications"
      produces "application/json"
      security [ bearerAuth: [] ]
      parameter name: :id, in: :path, type: :integer, required: true,
                description: "Notification ID owned by the authenticated Business"

      response "200", "notification delivery details" do
        schema "$ref" => "#/components/schemas/NotificationDetails"
        let(:Authorization) { "Bearer #{access_token.token}" }
        let!(:notification) do
          Notification.create!(
            business:, stripe_event_id: "evt_detail", stripe_payment_intent_id: "pi_detail",
            customer_phone: "+905551112233", amount_cents: 10_000, currency: "TRY",
            sender: "NOTIFY", message_body: "Ödemeniz alındı: 100.00 TRY",
            provider_message_id: "mock_17", status: :sent, sent_at: Time.current, attempts: 1,
          )
        end
        let(:id) { notification.id }

        run_test! do |response|
          details = response.parsed_body.fetch("notification")
          expect(details).to include(
            "id" => notification.id,
            "customer_phone" => "+905551112233",
            "message_body" => "Ödemeniz alındı: 100.00 TRY",
            "provider_message_id" => "mock_17",
            "status" => "sent",
          )
        end
      end

      response "404", "notification belongs to another Business or does not exist" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :not_found,
          SwaggerErrorExample.domain(Notifications::Errors.not_found)
        let(:Authorization) { "Bearer #{access_token.token}" }
        let!(:other_notification) do
          other_business = Business.create!(name: "Other Notification Business")
          Notification.create!(business: other_business, stripe_event_id: "evt_other_detail", stripe_payment_intent_id: "pi_other_detail")
        end
        let(:id) { other_notification.id }

        run_test!
      end

      response "401", "missing or invalid OAuth access token" do
        schema "$ref" => "#/components/schemas/Error"
        example "application/json", :invalid_token, SwaggerErrorExample.domain(Auth::Errors.invalid_token)
        let(:Authorization) { nil }
        let(:id) { 1 }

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
        let(:id) { 1 }

        before { stub_const("ApiRateLimiter::BUSINESS", { limit: 0, period: 1.minute }.freeze) }

        run_test!
      end
    end
  end
end
