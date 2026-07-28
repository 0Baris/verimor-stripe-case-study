module Api
  module V1
    class StripeAppUiController < BaseController
      after_action :set_cors_headers

      def link
        payload = signed_payload(required_additional_keys: %w[link_code], optional_additional_keys: %w[livemode])
        connection = StripeAppLinker.call(
          account_id: payload.fetch("account_id"),
          link_code: payload.fetch("link_code"),
          livemode: payload["livemode"],
        )

        render json: {
          connected: true,
          stripe_account_id: connection.stripe_account_id,
          scope: connection.scope,
        }
      end

      def status
        payload = signed_payload
        connection = StripeConnectionRepository.find_by_account_id(payload.fetch("account_id"), active: true)
        raise StripeIntegration::Errors.app_installation_not_found unless connection

        notification = NotificationRepository.ordered_for_business(connection.business).first
        render json: {
          connected: true,
          status: "connected",
          stripe_account_id: connection.stripe_account_id,
          last_notification: notification_payload(notification),
        }
      end

      def options
        head :no_content
      end

      private

      def signed_payload(required_additional_keys: [], optional_additional_keys: [])
        raw_payload = request.raw_post
        payload = JSON.parse(raw_payload)
        allowed_keys = %w[user_id account_id] + required_additional_keys + optional_additional_keys
        raise KeyError unless (payload.keys - allowed_keys).empty?
        required_additional_keys.each { |key| payload.fetch(key) }

        Stripe::Webhook::Signature.verify_header(
          raw_payload,
          request.headers[Stripe::Credential::SIGNATURE_HEADER].to_s,
          ENV.fetch("STRIPE_APP_SIGNING_SECRET"),
        )
        raise StripeIntegration::Errors.app_signature_invalid if payload["account_id"].to_s.blank? || payload["user_id"].to_s.blank?

        payload
      rescue JSON::ParserError, Stripe::SignatureVerificationError, KeyError, ArgumentError, TypeError
        raise StripeIntegration::Errors.app_signature_invalid
      end

      def notification_payload(notification)
        return nil unless notification

        {
          status: notification.status,
          amount_cents: notification.amount_cents,
          currency: notification.currency,
          sent_at: notification.sent_at,
          failure_reason: notification.failure_reason,
          attempts: notification.attempts,
          created_at: notification.created_at,
        }
      end

      def set_cors_headers
        response.set_header("Access-Control-Allow-Origin", "*")
        response.set_header("Access-Control-Allow-Methods", "POST, OPTIONS")
        response.set_header("Access-Control-Allow-Headers", "Content-Type, #{Stripe::Credential::SIGNATURE_HEADER}")
      end

      def rate_limit_policy
        ApiRateLimiter::STRIPE_UI
      end

      def api_business_authentication_required?
        false
      end

      def api_rate_limit_required?
        action_name != "options"
      end

      def rate_limit_scope
        RateLimit::Scope::STRIPE_UI
      end
    end
  end
end
