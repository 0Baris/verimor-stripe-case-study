module Portal
  class StripeInstallationsController < WebApplicationController
    def install
      @link_code, @link_record = StripeAppLinkCodeRepository.issue_for(current_business)
    end

    def show
      @connection = StripeConnectionRepository.for_business(current_business)
      unless @connection
        redirect_to root_path, alert: Portal::Copy::FLASH.fetch(:STRIPE_NOT_CONNECTED)
        return
      end

      @last_webhook = StripeWebhookDeliveryRepository.recent_for_connection(@connection).first
      @notifications = NotificationRepository.ordered_for_business(current_business).limit(20)
      @onboarding_steps = integration_onboarding_steps(
        connection: @connection,
        webhook_deliveries: StripeWebhookDeliveryRepository.for_connection(@connection),
        notifications: @notifications,
      )
    end
  end
end
