module Api
  module V1
    class AuthController < BaseController
      skip_before_action :authenticate_api_business!, only: %i[register login]

      def register
        result = BusinessRegistration.call(registration_params.to_h.symbolize_keys)
        render json: token_payload(result.business), status: :created
      end

      def login
        business = BusinessAuthenticator.call(**login_params.to_h.symbolize_keys)
        render json: token_payload(business)
      end

      def me
        render json: { business: PortalApiPayloads.business(current_business) }
      end

      private

      def registration_params
        params.require(:business).permit(:name, :email, :sms_sender_name, :password)
      end

      def login_params
        params.permit(:email, :password)
      end

      def token_payload(business)
        {
          access_token: ApiToken.issue(business),
          token_type: "Bearer",
          expires_in: Auth::ApiToken::TTL.to_i,
          business: PortalApiPayloads.business(business),
        }
      end

      def rate_limit_policy
        return ApiRateLimiter::REGISTRATION if action_name == "register"
        return ApiRateLimiter::SESSION_LOGIN if action_name == "login"

        super
      end

      def rate_limit_scope
        return RateLimit::Scope::REGISTRATION if action_name == "register"
        return RateLimit::Scope::SESSION_LOGIN if action_name == "login"

        super
      end
    end
  end
end
