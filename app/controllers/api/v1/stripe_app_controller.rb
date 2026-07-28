module Api
  module V1
    class StripeAppController < BaseController
      def install
        code, record = StripeAppLinkCodeRepository.issue_for(current_business)
        render json: {
          link_code: code,
          expires_at: record.expires_at,
          expires_in: StripeAppLinkCode::TTL.to_i,
        }
      end

      def installation
        connection = StripeConnectionRepository.for_business(current_business)
        raise StripeIntegration::Errors.app_installation_not_found unless connection

        render json: PortalApiPayloads.installation(connection, base_url: request.base_url)
      end
    end
  end
end
