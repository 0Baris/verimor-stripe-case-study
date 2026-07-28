module Portal
  class NotificationsController < WebApplicationController
    def retry_credit
      result = NotificationCreditRetry.call_all(business: current_business)
      redirect_to waiting_credit_notifications_path, notice: retry_notice(result)
    end

    def retry_credit_notification
      notification = NotificationRepository.find_for_business!(current_business, params[:id])
      result = NotificationCreditRetry.call(notification:, business: current_business)
      redirect_to waiting_credit_notifications_path, notice: retry_notice(result)
    end

    def index
      @status = params[:status].to_s
      if @status == "waiting_for_credit"
        redirect_to waiting_credit_notifications_path(request.query_parameters.except("status"))
        return
      end

      @phone_query = params[:phone].to_s
      @payment_query = params[:payment_id].to_s.strip
      @event_query = params[:event_id].to_s.strip
      @notifications = NotificationRepository.ordered_for_business(current_business)
      @waiting_for_credit_count = NotificationRepository.waiting_for_credit_for_business(current_business).count
      if @status.present? && Notification.statuses.key?(@status)
        @notifications = @notifications.public_send(@status)
      elsif @status.present?
        redirect_to notifications_path, alert: Portal::Copy::FLASH.fetch(:INVALID_NOTIFICATION_STATUS)
        return
      end

      @notifications = NotificationRepository.filter(
        @notifications,
        phone: @phone_query,
        payment_id: @payment_query,
        event_id: @event_query,
      )
    end

    def waiting_for_credit
      @notifications = NotificationRepository.waiting_for_credit_for_business(current_business)
      @available_credits = current_business.demo_credits.to_i
      @eligible_count = NotificationRepository.eligible_waiting_for_credit_for_business(
        current_business,
        max_age_seconds: current_business.credit_waiting_max_age_seconds,
      ).count
      @queued_count = NotificationRepository.queued_waiting_for_credit_for_business(current_business).count
      @expired_count = NotificationRepository.expired_waiting_for_credit_for_business(
        current_business,
        max_age_seconds: current_business.credit_waiting_max_age_seconds,
      ).count
      @sendable_count = [
        @available_credits - @queued_count,
        @eligible_count,
      ].min.clamp(0, @available_credits)
      @max_age_options = Notifications::CreditWaiting::MAX_AGE_OPTIONS
    end

    def update_credit_waiting_settings
      max_age = params[:credit_waiting_max_age_seconds].to_i
      unless Notifications::CreditWaiting::MAX_AGE_OPTIONS.value?(max_age)
        redirect_to waiting_credit_notifications_path, alert: Portal::Copy::FLASH.fetch(:INVALID_CREDIT_WAITING_AGE)
        return
      end

      BusinessRepository.update!(
        current_business,
        auto_send_credit_waiting_sms: ActiveModel::Type::Boolean.new.cast(params[:auto_send_credit_waiting_sms]),
        credit_waiting_max_age_seconds: max_age,
      )
      redirect_to waiting_credit_notifications_path, notice: "Bekleyen SMS ayarları güncellendi."
    end

    def show
      @notification = NotificationRepository.find_for_business!(current_business, params[:id])
      connection = StripeConnectionRepository.for_business(current_business)
      @webhook_delivery = StripeWebhookDeliveryRepository.find_for_event(
        connection,
        @notification.stripe_event_id,
      )
    end

    private

    def retry_notice(result)
      return Portal::Copy::FLASH.fetch(:CREDIT_RETRY_EXPIRED) if result.expired_count.positive? && result.queued_count.zero?

      if result.queued_count.positive?
        message_key = result.remaining_count.positive? ? :CREDIT_RETRY_QUEUED_WITH_REMAINING : :CREDIT_RETRY_QUEUED
        Portal::Copy::FLASH.fetch(message_key) % {
          queued: result.queued_count,
          count: result.queued_count,
          remaining: result.remaining_count,
        }
      elsif result.remaining_count.positive?
        Portal::Copy::FLASH.fetch(:CREDIT_RETRY_NO_CAPACITY) % { remaining: result.remaining_count }
      else
        Portal::Copy::FLASH.fetch(:CREDIT_RETRY_NOOP)
      end
    end
  end
end
