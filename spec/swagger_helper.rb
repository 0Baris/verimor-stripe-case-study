# frozen_string_literal: true

require "rails_helper"

module SwaggerErrorExample
  DOCUMENTED_ERRORS = {
    auth_invalid_request: Auth::Errors.invalid_request,
    auth_invalid_credentials: Auth::Errors.invalid_credentials,
    auth_csrf_invalid: Auth::Errors.csrf_invalid,
    auth_required_field: Auth::Errors.required_field(field: :email),
    auth_invalid_email: Auth::Errors.invalid_email,
    auth_password_too_weak: Auth::Errors.password_too_weak,
    auth_email_already_registered: Auth::Errors.email_already_registered,
    notifications_not_found: Notifications::Errors.not_found,
    stripe_account_not_connected: StripeIntegration::Errors.account_not_connected,
    stripe_api_key_invalid: StripeIntegration::Errors.api_key_invalid,
    stripe_invalid_webhook_signature: StripeIntegration::Errors.invalid_webhook_signature,
    rate_limited: RateLimit::Errors.exceeded,
  }.freeze

  def self.domain(exception, details: nil)
    { error: { code: exception.code, message: exception.message, details: } }
  end
end

RSpec.configure do |config|
  config.openapi_root = Rails.root.join("swagger").to_s
  config.openapi_specs = {
    "v1/swagger.yaml" => {
      openapi: "3.0.1",
      info: {
        title: "Verimor Stripe API",
        version: "v1",
        description: "Bearer JWT ile korunan Verimor API. Portal cookie session kullanır; API ise aynı iş servislerini Bearer token ile çağırır."
      },
      paths: {},
      servers: [{ url: "/", description: "Current origin" }],
      components: {
        securitySchemes: {
          bearerAuth: {
            type: :http,
            scheme: :bearer,
            bearerFormat: "JWT",
            description: "POST /api/v1/auth/login veya /register ile alınan, iki saat geçerli JWT."
          }
        },
        schemas: {
          ApiError: {
            type: :object,
            properties: {
              code: { type: :string }, message: { type: :string }, details: { nullable: true }
            },
            required: %w[code message]
          },
          Error: {
            type: :object,
            properties: { error: { "$ref" => "#/components/schemas/ApiError" } },
            required: [ "error" ]
          },
          ApiAuthentication: {
            type: :object,
            properties: {
              access_token: { type: :string, format: :password },
              token_type: { type: :string, example: "Bearer" },
              expires_in: { type: :integer, example: 7200 },
              business: {
                type: :object,
                properties: {
                  id: { type: :integer }, public_id: { type: :string }, name: { type: :string }, email: { type: :string, format: :email }
                }
              }
            },
            required: %w[access_token token_type expires_in business]
          },
          Notification: {
            type: :object,
            properties: {
              id: { type: :integer }, status: { type: :string, enum: Notification.statuses.keys },
              stripe_payment_intent_id: { type: :string, nullable: true }, stripe_event_id: { type: :string },
              stripe_event_type: { type: :string }, stripe_resource_id: { type: :string }, amount_cents: { type: :integer, nullable: true },
              currency: { type: :string }, customer_phone: { type: :string, nullable: true, example: "+90******2233", description: "Maskeli" },
              sender: { type: :string, nullable: true }, sent_at: { type: :string, format: "date-time", nullable: true },
              failure_reason: { type: :string, nullable: true }, attempts: { type: :integer }, provider_message_id: { type: :string, nullable: true },
              sms_enqueued_at: { type: :string, format: "date-time", nullable: true }, created_at: { type: :string, format: "date-time" }
            },
            required: %w[id status stripe_event_id stripe_event_type stripe_resource_id attempts created_at]
          },
          Notifications: {
            type: :object, properties: { notifications: { type: :array, items: { "$ref" => "#/components/schemas/Notification" } } }, required: [ "notifications" ]
          },
          SmsTemplate: {
            type: :object,
            properties: {
              event_type: { type: :string }, description: { type: :string },
              message: { type: :string, pattern: "\\{tutar\\}" }, active: { type: :boolean }
            },
            required: %w[event_type description message active]
          },
          WebhookAccepted: {
            type: :object,
            properties: { accepted: { type: :boolean }, duplicate: { type: :boolean }, ignored: { type: :boolean } },
            required: %w[accepted duplicate ignored]
          }
        }
      }
    }
  }
  config.openapi_format = :yaml
end
