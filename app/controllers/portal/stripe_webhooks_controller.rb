module Portal
  class StripeWebhooksController < WebApplicationController
    def update
      raise StripeIntegration::Errors.webhook_secret_invalid if params[:webhook_signing_secret].to_s.strip.blank?

      StripeCredentialUpdate.call(
        business: current_business,
        webhook_signing_secret: params[:webhook_signing_secret],
      )
      redirect_to stripe_installation_path, notice: Portal::Copy::FLASH.fetch(:WEBHOOK_SECRET_SAVED)
    rescue DomainException => error
      redirect_to stripe_installation_path, alert: error.message
    end
  end
end
