module Portal
  class StripeIntegrationsController < WebApplicationController
    def destroy
      unless params[:confirmation].to_s == "TEMİZLE"
        redirect_to stripe_installation_path, alert: Portal::Copy::FLASH.fetch(:CLEANUP_CONFIRMATION_REQUIRED)
        return
      end

      StripeIntegrationCleanup.call(business: current_business)
      redirect_to stripe_install_path, notice: Portal::Copy::FLASH.fetch(:INTEGRATION_CLEANED)
    end
  end
end
