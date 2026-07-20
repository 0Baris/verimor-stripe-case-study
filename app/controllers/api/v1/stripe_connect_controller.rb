module Api
  module V1
    class StripeConnectController < ApplicationController
      skip_before_action :authenticate_business!, only: :callback

      def new
        state = StripeConnectState.generate(business_id: current_business.id)
        return render json: { authorize_url: authorize_url(state) } if params[:redirect] == "false"

        redirect_to authorize_url(state), allow_other_host: true
      end

      def callback
        business = Business.find_by(id: StripeConnectState.business_id(params[:state]))
        raise StripeIntegration::Errors.connect_state_invalid unless business

        response = Stripe::OAuth.token(grant_type: "authorization_code", code: params[:code])
        connection = StripeConnectionUpsert.call(business:, oauth_response: response)

        render json: { status: "connected", stripe_account_id: connection.stripe_account_id }
      rescue Stripe::StripeError
        raise StripeIntegration::Errors.connection_failed
      end

      private

      def authorize_url(state)
        "https://connect.stripe.com/oauth/authorize?" + {
          response_type: "code",
          client_id: ENV.fetch("STRIPE_OAUTH_CLIENT_ID"),
          scope: "read_write",
          redirect_uri: callback_url,
          state:,
        }.to_query
      end

      def callback_url
        api_v1_stripe_connect_callback_url(host: request.host, protocol: request.headers["X-Forwarded-Proto"].presence || request.protocol)
      end
    end
  end
end
