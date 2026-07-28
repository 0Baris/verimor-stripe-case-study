module Portal
  class CreditsController < WebApplicationController
    def create
      amount = Notifications::DemoCredit::TEST_AMOUNT
      BusinessRepository.add_demo_credits!(current_business, amount)
      redirect_to root_path, notice: Portal::Copy::DEMO_CREDITS_ADDED % { amount: amount }
    end

    def destroy
      unless params[:confirmation].to_s == "TEMİZLE"
        redirect_to root_path, alert: Portal::Copy::FLASH.fetch(:CLEANUP_CONFIRMATION_REQUIRED)
        return
      end

      BusinessRepository.reset_demo_credits!(current_business)
      redirect_to root_path, notice: Portal::Copy::DEMO_CREDITS_REMOVED
    end

  end
end
