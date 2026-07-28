module Api
  module V1
    class WebhookDeliveriesController < BaseController
      def index
        connection = StripeConnectionRepository.for_business(current_business)
        deliveries = StripeWebhookDeliveryRepository.ordered_for_connection(connection)
        render json: { webhook_deliveries: deliveries.map { |delivery| PortalApiPayloads.webhook_delivery(delivery) } }
      end

      def show
        connection = StripeConnectionRepository.for_business(current_business)
        delivery = StripeWebhookDeliveryRepository.find_for_connection!(connection, params[:id])
        render json: { webhook_delivery: PortalApiPayloads.webhook_delivery(delivery, detail: true) }
      end
    end
  end
end
