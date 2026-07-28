module Api
  module V1
    module Webhooks
      class StripeController < Api::V1::BaseController
        def create
          connection = StripeConnectionRepository.find_by_webhook_public_id(params[:webhook_public_id])
          raise StripeIntegration::Errors.unknown_webhook_business unless connection

          raw_payload = request.raw_post
          raise StripeIntegration::Errors.webhook_payload_too_large if raw_payload.bytesize > Stripe::Credential::MAX_WEBHOOK_PAYLOAD_BYTES

          signing_secret = connection.webhook_signing_secret
          raise StripeIntegration::Errors.webhook_secret_not_configured if signing_secret.blank?

          event = Stripe::Webhook.construct_event(
            raw_payload,
            request.headers[Stripe::Credential::SIGNATURE_HEADER],
            signing_secret,
          )
          webhook_delivery = StripeWebhookDeliveryRepository.create!(
            connection:,
            attributes: {
              raw_payload:,
              stripe_signature: request.headers[Stripe::Credential::SIGNATURE_HEADER],
              stripe_event_id: event.id,
              event_type: event.type,
              status: :verified,
            },
          )
          if event.account.present? && event.account != connection.stripe_account_id
            raise StripeIntegration::Errors.webhook_account_mismatch
          end

          result = StripeWebhookProcessor.call(event, connection:)
          StripeWebhookDeliveryRepository.update!(
            connection:,
            delivery: webhook_delivery,
            attributes: {
              status: webhook_status(result),
              processing_error: result.processing_reason,
              processed_at: Time.current,
            },
          )

          render json: {
            accepted: true,
            duplicate: result.duplicate?,
            ignored: result.ignored?
          }, status: :accepted
        rescue Stripe::SignatureVerificationError, JSON::ParserError
          if connection
            StripeWebhookDeliveryRepository.create!(
              connection:,
              attributes: {
                raw_payload: raw_payload,
                stripe_signature: request.headers[Stripe::Credential::SIGNATURE_HEADER],
                status: :rejected,
                processing_error: StripeIntegration::ProcessingReason::INVALID_SIGNATURE,
                processed_at: Time.current,
              },
            )
          end
          raise StripeIntegration::Errors.invalid_webhook_signature
        rescue StandardError => error
          if webhook_delivery
            StripeWebhookDeliveryRepository.update!(
              connection:,
              delivery: webhook_delivery,
              attributes: {
                status: :failed,
                processing_error: error.respond_to?(:code) ? error.code : error.class.name,
                processed_at: Time.current,
              },
            )
          end
          raise
        end

        private

        def api_business_authentication_required?
          false
        end

        def api_rate_limit_required?
          false
        end

        def webhook_status(result)
          return :duplicate if result.duplicate?
          return :ignored if result.ignored?

          :processed
        end
      end
    end
  end
end
