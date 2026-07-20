module Api
  module V1
    class CheckoutSessionsController < ApplicationController
      def create
        result = CheckoutSessionCreator.call(
          business: current_business,
          amount_cents: checkout_session_params[:amount_cents],
        )

        render json: {
          checkout_session: {
            id: result.session.id,
            url: result.session.url,
          }
        }, status: :created
      end

      private

      def checkout_session_params
        params.require(:checkout_session).permit(:amount_cents)
      end
    end
  end
end
