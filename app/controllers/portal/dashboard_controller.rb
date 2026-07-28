module Portal
  class DashboardController < WebApplicationController
    def show
      @connection = StripeConnectionRepository.for_business(current_business)
      @notifications = NotificationRepository.ordered_for_business(current_business).limit(20)
      @pending_notification_count = NotificationRepository.for_business(current_business).pending.count
      @waiting_for_credit_count = NotificationRepository.waiting_for_credit_for_business(current_business).count
      @webhook_deliveries = StripeWebhookDeliveryRepository.recent_for_connection(@connection, limit: 10)
      @onboarding_steps = integration_onboarding_steps(
        connection: @connection,
        webhook_deliveries: @webhook_deliveries,
        notifications: @notifications,
      )
    end
  end
end
