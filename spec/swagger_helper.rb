# frozen_string_literal: true

require "rails_helper"

module SwaggerErrorExample
  DOCUMENTED_ERRORS = {
    auth_validation: Auth::Errors.validation_error,
    auth_invalid_request: Auth::Errors.invalid_request,
    auth_invalid_token: Auth::Errors.invalid_token,
    oauth_invalid_client: Auth::Errors.oauth_invalid_client,
    sms_template_not_found: Sms::Errors.template_not_found,
    sms_validation: Sms::Errors.validation_error,
    sms_amount_placeholder_required: Sms::Errors.amount_placeholder_required,
    stripe_account_not_connected: StripeIntegration::Errors.account_not_connected,
    stripe_connect_state_invalid: StripeIntegration::Errors.connect_state_invalid,
    stripe_account_already_connected: StripeIntegration::Errors.account_already_connected,
    checkout_amount_below_minimum: StripeIntegration::Errors.checkout_amount_below_minimum,
    stripe_invalid_webhook_signature: StripeIntegration::Errors.invalid_webhook_signature,
    stripe_unknown_webhook_business: StripeIntegration::Errors.unknown_webhook_business,
    stripe_webhook_payment_conflict: StripeIntegration::Errors.webhook_payment_conflict,
    stripe_checkout_failed: StripeIntegration::Errors.checkout_failed,
    rate_limited: RateLimit::Errors.exceeded,
  }.freeze

  def self.domain(exception, details: nil)
    {
      error: {
        code: exception.code,
        message: exception.message,
        details:,
      }
    }
  end

  def self.oauth(exception)
    {
      error: exception.code,
      error_description: exception.message,
    }
  end
end

RSpec.configure do |config|
  config.openapi_root = Rails.root.join("swagger").to_s

  config.openapi_specs = {
    "v1/swagger.yaml" => {
      openapi: "3.0.1",
      info: {
        title: "Verimor Stripe Case Study API",
        version: "v1",
        description: "Multi-tenant Stripe → SMS notification bridge"
      },
      paths: {},
      servers: [
        {
          url: "/",
          description: "Current origin, including Cloudflare Tunnel"
        }
      ],
      components: {
        securitySchemes: {
          bearerAuth: {
            type: :http,
            scheme: :bearer,
            bearerFormat: "OAuth2 access token",
            description: "Obtain this token from POST /api/v1/oauth/token using client_credentials."
          }
        },
        schemas: {
          ApiError: {
            type: :object,
            properties: {
              code: { type: :string },
              message: { type: :string },
              details: { nullable: true, description: "Optional field-level validation or diagnostic data." }
            },
            required: %w[code message]
          },
          Error: {
            type: :object,
            properties: { error: { "$ref" => "#/components/schemas/ApiError" } },
            required: [ "error" ]
          },
          OAuthError: {
            type: :object,
            properties: {
              error: { type: :string },
              error_description: { type: :string }
            },
            required: [ "error" ]
          },
          BusinessRegistration: {
            type: :object,
            properties: {
              business: {
                type: :object,
                properties: {
                  id: { type: :integer, example: 42 },
                  public_id: { type: :string, format: :uuid },
                  name: { type: :string, example: "Kırtasiye AŞ" }
                },
                required: %w[id public_id name]
              },
              client_id: { type: :string, example: "client_id_only_shown_once" },
              client_secret: { type: :string, example: "client_secret_only_shown_once" },
              stripe_setup_url: { type: :string, format: :uri },
              warning: { type: :string }
            },
            required: %w[business client_id client_secret stripe_setup_url warning]
          },
          SmsTemplateAttributes: {
            type: :object,
            description: "The single active payment-success SMS template for the authenticated Business.",
            properties: {
              sender: { type: :string, example: "KIRTASIYE", description: "SMS sender name." },
              message: {
                type: :string,
                example: "Ödemeniz alındı: {tutar}",
                description: "SMS body. Required: the {tutar} placeholder, rendered as paid amount and currency.",
                pattern: "\\{tutar\\}"
              },
              active: { type: :boolean, example: true }
            },
            required: %w[sender message active]
          },
          SmsTemplateRequest: {
            type: :object,
            properties: {
              sms_template: {
                "$ref" => "#/components/schemas/SmsTemplateInput"
              }
            },
            required: [ "sms_template" ]
          },
          SmsTemplateInput: {
            type: :object,
            properties: {
              sender: { type: :string, example: "KIRTASIYE", description: "SMS sender name." },
              message: {
                type: :string,
                example: "Ödemeniz alındı: {tutar}",
                description: "Required: use {tutar} for the paid amount and currency.",
                pattern: "\\{tutar\\}"
              }
            },
            required: %w[sender message]
          },
          SmsTemplate: {
            type: :object,
            properties: {
              sms_template: {
                "$ref" => "#/components/schemas/SmsTemplateAttributes"
              }
            },
            required: [ "sms_template" ]
          },
          Notification: {
            type: :object,
            properties: {
              id: { type: :integer, example: 17 },
              status: { type: :string, enum: %w[pending sent failed] },
              stripe_payment_intent_id: { type: :string, example: "pi_123" },
              amount_cents: { type: :integer, example: 1250, nullable: true },
              currency: { type: :string, example: "TRY" },
              sender: { type: :string, example: "KIRTASIYE", nullable: true },
              sent_at: { type: :string, format: "date-time", nullable: true },
              failure_reason: { type: :string, nullable: true },
              attempts: { type: :integer, example: 1 },
              created_at: { type: :string, format: "date-time" }
            },
            required: %w[id status stripe_payment_intent_id currency created_at]
          },
          NotificationDetails: {
            type: :object,
            description: "Full delivery record. Phone number and message body are only returned to the notification's owning Business.",
            properties: {
              notification: {
                allOf: [
                  { "$ref" => "#/components/schemas/Notification" },
                  {
                    type: :object,
                    properties: {
                      stripe_event_id: { type: :string, example: "evt_123" },
                      customer_phone: { type: :string, example: "+905551112233", nullable: true },
                      message_body: { type: :string, example: "Ödemeniz alındı: 100.00 TRY", nullable: true },
                      provider_message_id: { type: :string, nullable: true },
                      updated_at: { type: :string, format: "date-time" }
                    },
                    required: %w[stripe_event_id customer_phone message_body updated_at]
                  }
                ]
              }
            },
            required: [ "notification" ]
          },
          Notifications: {
            type: :object,
            properties: {
              notifications: { type: :array, items: { "$ref" => "#/components/schemas/Notification" } }
            },
            required: [ "notifications" ]
          },
          CheckoutSession: {
            type: :object,
            properties: {
              checkout_session: {
                type: :object,
                properties: {
                  id: { type: :string, example: "cs_test_123" },
                  url: { type: :string, format: :uri }
                },
                required: %w[id url]
              }
            },
            required: [ "checkout_session" ]
          },
          StripeConnection: {
            type: :object,
            properties: {
              status: { type: :string, example: "connected" },
              stripe_account_id: { type: :string, example: "acct_123" }
            },
            required: %w[status stripe_account_id]
          },
          WebhookAccepted: {
            type: :object,
            properties: {
              accepted: { type: :boolean, example: true },
              duplicate: { type: :boolean, example: false },
              ignored: { type: :boolean, example: false }
            },
            required: %w[accepted duplicate ignored]
          }
        }
      }
    }
  }

  config.openapi_format = :yaml
end
