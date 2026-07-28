module Portal
  class StripeCredentialsController < WebApplicationController
    def update
      StripeCredentialUpdate.call(
        business: current_business,
        api_key: params[:stripe_api_key],
        webhook_signing_secret: params[:webhook_signing_secret],
      )
      redirect_to stripe_installation_path, notice: Portal::Copy::FLASH.fetch(:CREDENTIALS_SAVED)
    rescue DomainException => error
      redirect_to stripe_installation_path, alert: error.message
    end
  end
end
