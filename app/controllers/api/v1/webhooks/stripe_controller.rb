module Api
  module V1
    module Webhooks
      class StripeController < ApplicationController
        skip_before_action :authenticate_business!
        skip_before_action :enforce_rate_limit!

        def create
          webhook_delivery = StripeWebhookDelivery.create!(
            raw_payload: request.raw_post,
            stripe_signature: request.headers["Stripe-Signature"],
          )
          event = Stripe::Webhook.construct_event(
            webhook_delivery.raw_payload,
            request.headers["Stripe-Signature"],
            ENV.fetch("STRIPE_WEBHOOK_SECRET"),
          )
          webhook_delivery.update!(
            stripe_event_id: event.id,
            event_type: event.type,
            stripe_account_id: event.account,
            status: :verified,
          )
          result = StripeWebhookProcessor.call(event)
          webhook_delivery.update!(
            status: webhook_status(result),
            processed_at: Time.current,
          )

          render json: {
            accepted: true,
            duplicate: result.duplicate?,
            ignored: result.ignored?
          }, status: :accepted
        rescue Stripe::SignatureVerificationError, JSON::ParserError
          webhook_delivery&.update!(
            status: :rejected,
            processing_error: "invalid_signature",
            processed_at: Time.current,
          )
          raise StripeIntegration::Errors.invalid_webhook_signature
        rescue StandardError => error
          webhook_delivery&.update!(
            status: :failed,
            processing_error: error.class.name,
            processed_at: Time.current,
          )
          raise
        end

        private

        def webhook_status(result)
          return :duplicate if result.duplicate?
          return :ignored if result.ignored?

          :processed
        end
      end
    end
  end
end
