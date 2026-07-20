module Api
  module V1
    class NotificationsController < ApplicationController
      def index
        notifications = current_business.notifications.order(created_at: :desc)
        notifications = notifications.public_send(params[:status]) if status_filter?

        render json: {
          notifications: notifications.map { |notification| notification_payload(notification) }
        }
      end

      def show
        notification = current_business.notifications.find(params[:id])

        render json: { notification: notification_detail_payload(notification) }
      end

      private

      def status_filter?
        return false if params[:status].blank?

        raise Auth::Errors.invalid_request(details: { parameter: "status" }) unless Notification.statuses.key?(params[:status])

        true
      end

      def notification_payload(notification)
        {
          id: notification.id,
          status: notification.status,
          stripe_payment_intent_id: notification.stripe_payment_intent_id,
          amount_cents: notification.amount_cents,
          currency: notification.currency,
          sender: notification.sender,
          sent_at: notification.sent_at,
          failure_reason: notification.failure_reason,
          attempts: notification.attempts,
          created_at: notification.created_at,
        }
      end

      def notification_detail_payload(notification)
        notification_payload(notification).merge(
          stripe_event_id: notification.stripe_event_id,
          customer_phone: notification.customer_phone,
          message_body: notification.message_body,
          provider_message_id: notification.provider_message_id,
          updated_at: notification.updated_at,
        )
      end
    end
  end
end
