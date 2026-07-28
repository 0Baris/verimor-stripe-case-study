module Api
  module V1
    class CreditWaitingNotificationsController < BaseController
      def index
        notifications = NotificationRepository.waiting_for_credit_for_business(current_business)
        eligible = NotificationRepository.eligible_waiting_for_credit_for_business(
          current_business,
          max_age_seconds: current_business.credit_waiting_max_age_seconds,
        )
        queued = NotificationRepository.queued_waiting_for_credit_for_business(current_business)

        render json: {
          demo_credits: current_business.demo_credits,
          sendable_count: [ current_business.demo_credits.to_i - queued.count, eligible.count ].min.clamp(0, current_business.demo_credits.to_i),
          queued_count: queued.count,
          expired_count: NotificationRepository.expired_waiting_for_credit_for_business(
            current_business,
            max_age_seconds: current_business.credit_waiting_max_age_seconds,
          ).count,
          settings: settings_payload,
          notifications: notifications.map { |notification| PortalApiPayloads.notification(notification) },
        }
      end

      def update_settings
        max_age = params[:credit_waiting_max_age_seconds].to_i
        unless Notifications::CreditWaiting::MAX_AGE_OPTIONS.value?(max_age)
          raise Auth::Errors.invalid_request(details: { parameter: "credit_waiting_max_age_seconds" })
        end

        BusinessRepository.update!(
          current_business,
          auto_send_credit_waiting_sms: ActiveModel::Type::Boolean.new.cast(params[:auto_send_credit_waiting_sms]),
          credit_waiting_max_age_seconds: max_age,
        )
        render json: { settings: settings_payload }
      end

      def retry_all
        render json: retry_payload(NotificationCreditRetry.call_all(business: current_business))
      end

      def retry_one
        notification = NotificationRepository.find_for_business!(current_business, params[:id])
        render json: retry_payload(NotificationCreditRetry.call(notification:, business: current_business))
      end

      private

      def settings_payload
        {
          auto_send_credit_waiting_sms: current_business.auto_send_credit_waiting_sms,
          credit_waiting_max_age_seconds: current_business.credit_waiting_max_age_seconds,
        }
      end

      def retry_payload(result)
        {
          queued_count: result.queued_count,
          skipped_count: result.skipped_count,
          remaining_count: result.remaining_count,
          expired_count: result.expired_count,
        }
      end
    end
  end
end
