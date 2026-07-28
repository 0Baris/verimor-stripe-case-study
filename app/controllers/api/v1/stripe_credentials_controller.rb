module Api
  module V1
    class StripeCredentialsController < BaseController
      def update
        if params[:stripe_api_key].to_s.strip.blank? && params[:webhook_signing_secret].to_s.strip.blank?
          raise Auth::Errors.invalid_request(
            details: { parameters: %w[stripe_api_key webhook_signing_secret] },
          )
        end

        result = StripeCredentialUpdate.call(
          business: current_business,
          api_key: params[:stripe_api_key],
          webhook_signing_secret: params[:webhook_signing_secret],
        )
        connection = result.connection.reload

        render json: {
          configured: connection.api_key.present? && connection.webhook_signing_secret.present?,
          stripe_account_id: connection.stripe_account_id,
          scope: connection.scope,
        }
      end
    end
  end
end
