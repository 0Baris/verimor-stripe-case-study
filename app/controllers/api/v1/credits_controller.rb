module Api
  module V1
    class CreditsController < BaseController
      def create
        amount = Notifications::DemoCredit::TEST_AMOUNT
        BusinessRepository.add_demo_credits!(current_business, amount)
        render json: { demo_credits: current_business.reload.demo_credits, added: amount }
      end

      def destroy
        raise Auth::Errors.invalid_request(details: { parameter: "confirmation" }) unless params[:confirmation].to_s == "TEMİZLE"

        BusinessRepository.reset_demo_credits!(current_business)
        render json: { demo_credits: current_business.reload.demo_credits }
      end
    end
  end
end
