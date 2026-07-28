module Api
  module V1
    class NotificationsController < BaseController
      def index
        notifications = NotificationRepository.ordered_for_business(current_business)
        notifications = notifications.public_send(params[:status]) if status_filter?
        notifications = filter_notifications(notifications)

        render json: {
          notifications: notifications.map { |notification| PortalApiPayloads.notification(notification) }
        }
      end

      def show
        notification = NotificationRepository.find_for_business!(current_business, params[:id])

        render json: { notification: PortalApiPayloads.notification(notification, detail: true) }
      end

      private

      def status_filter?
        return false if params[:status].blank?

        raise Auth::Errors.invalid_request(details: { parameter: "status" }) unless Notification.statuses.key?(params[:status])

        true
      end

      def filter_notifications(scope)
        NotificationRepository.filter(
          scope,
          phone: params[:phone],
          payment_id: params[:payment_id],
          event_id: params[:event_id],
        )
      end
    end
  end
end
