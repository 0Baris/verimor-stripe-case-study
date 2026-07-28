module Api
  module V1
    class StripeIntegrationsController < BaseController
      def destroy
        raise Auth::Errors.invalid_request(details: { parameter: "confirmation" }) unless params[:confirmation].to_s == "TEMİZLE"

        StripeIntegrationCleanup.call(business: current_business)
        head :no_content
      end
    end
  end
end
