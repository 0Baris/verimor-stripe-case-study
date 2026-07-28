module Api
  module V1
    class DashboardsController < BaseController
      def show
        connection = StripeConnectionRepository.for_business(current_business)
        notifications = NotificationRepository.ordered_for_business(current_business).limit(20)
        deliveries = StripeWebhookDeliveryRepository.recent_for_connection(connection, limit: 10)

        render json: {
          business: PortalApiPayloads.business(current_business),
          demo_credits: current_business.demo_credits,
          notification_counts: {
            pending: NotificationRepository.for_business(current_business).pending.count,
            waiting_for_credit: NotificationRepository.waiting_for_credit_for_business(current_business).count,
          },
          stripe_installation: connection && PortalApiPayloads.installation(connection, base_url: request.base_url),
          onboarding: onboarding(connection),
          notifications: notifications.map { |notification| PortalApiPayloads.notification(notification) },
          webhook_deliveries: deliveries.map { |delivery| PortalApiPayloads.webhook_delivery(delivery) },
        }
      end

      private

      def onboarding(connection)
        [
          { key: "business_ready", complete: true },
          { key: "stripe_app_linked", complete: connection.present? },
          { key: "api_key_verified", complete: connection&.api_key.present? },
          { key: "webhook_url_created", complete: connection&.webhook_public_id.present? },
          { key: "webhook_secret_configured", complete: connection&.webhook_signing_secret.present? },
          { key: "first_webhook_received", complete: StripeWebhookDeliveryRepository.for_business(current_business).exists? },
          { key: "first_sms_sent", complete: NotificationRepository.for_business(current_business).sent.exists? },
        ]
      end
    end
  end
end
