module Api
  module V1
    class BusinessesController < ApplicationController
      skip_before_action :authenticate_business!, only: :create

      def create
        result = BusinessRegistration.call(business_params.to_h.symbolize_keys)

        render json: {
          business: { id: result.business.id, public_id: result.business.public_id, name: result.business.name },
          client_id: result.oauth_application.uid,
          client_secret: result.oauth_application.secret,
          stripe_setup_url: api_v1_stripe_connect_url,
          warning: "Client credentials are only shown once. Store them securely."
        }, status: :created
      end

      private

      def rate_limit_policy
        ApiRateLimiter::REGISTRATION
      end

      def rate_limit_scope
        "business_registration"
      end

      def business_params
        params.require(:business).permit(:name, :sms_sender_name)
      end
    end
  end
end
