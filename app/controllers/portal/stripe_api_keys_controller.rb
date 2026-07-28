module Portal
  class StripeApiKeysController < WebApplicationController
    def update
      StripeApiKeyUpsert.call(
        business: current_business,
        api_key: params[:stripe_api_key],
      )
      redirect_to stripe_installation_path, notice: Portal::Copy::FLASH.fetch(:API_KEY_SAVED)
    rescue DomainException => error
      redirect_to stripe_installation_path, alert: error.message
    end
  end
end
