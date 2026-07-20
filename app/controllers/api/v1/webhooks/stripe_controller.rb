module Api
  module V1
    module Webhooks
      class StripeController < ApplicationController
        skip_before_action :authenticate_business!
        skip_before_action :enforce_rate_limit!

        def create
          event = Stripe::Webhook.construct_event(
            request.raw_post,
            request.headers["Stripe-Signature"],
            ENV.fetch("STRIPE_WEBHOOK_SECRET"),
          )
          result = StripeWebhookProcessor.call(event)

          render json: {
            accepted: true,
            duplicate: result.duplicate?,
            ignored: result.ignored?,
          }, status: :accepted
        rescue Stripe::SignatureVerificationError, JSON::ParserError
          raise StripeIntegration::Errors.invalid_webhook_signature
        end
      end
    end
  end
end
