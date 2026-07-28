class WebApplicationController < ApplicationController
  layout "portal"

  helper_method :current_business, :logged_in?, :masked_account_id, :masked_api_key, :masked_webhook_secret, :webhook_endpoint_url, :masked_phone, :status_label, :status_badge_class, :webhook_status_label, :portal_nav_active?

  before_action :require_business_session!
  rescue_from ActionController::InvalidAuthenticityToken, with: :handle_invalid_authenticity_token
  rescue_from ActiveRecord::RecordNotFound, with: :render_portal_not_found

  private

  def logged_in?
    current_business.present?
  end

  def current_business
    return @current_business if defined?(@current_business)
    return @current_business = nil if session[:business_id].blank?

    @current_business = BusinessRepository.find_by_id(session[:business_id])
  end

  def require_business_session!
    return if current_business

    reset_session
    redirect_to login_path
  end

  def handle_invalid_authenticity_token
    reset_session
    redirect_to login_path, alert: Portal::Copy::FLASH.fetch(:CSRF_EXPIRED)
  end

  def render_portal_not_found
    render template: "errors/not_found", status: :not_found
  end

  def masked_account_id(account_id)
    return "—" if account_id.blank?

    "#{account_id.first(5)}...#{account_id.last(4)}"
  end

  def masked_api_key(api_key)
    return "—" if api_key.blank?

    "#{api_key.first(8)}••••••••#{api_key.last(4)}"
  end

  def masked_webhook_secret(secret)
    return "—" if secret.blank?

    "#{secret.first(8)}••••••••#{secret.last(4)}"
  end

  def webhook_endpoint_url(connection)
    base_url = ENV["PUBLIC_BASE_URL"].presence || request.base_url
    "#{base_url.chomp("/")}" + connection.webhook_path
  end

  def masked_phone(phone)
    return "—" if phone.blank?

    "#{phone.first(3)}******#{phone.last(4)}"
  end

  def status_label(status)
    Portal::Copy::STATUS_LABELS.fetch(status.to_s, status.to_s)
  end

  def status_badge_class(status)
    Portal::Copy::STATUS_BADGE_CLASSES.fetch(status.to_s, "text-bg-light")
  end

  def webhook_status_label(status)
    Portal::Copy::WEBHOOK_STATUS_LABELS.fetch(status.to_s, status.to_s)
  end

  def portal_nav_active?(section)
    path = request.path

    case section.to_sym
    when :dashboard
      path == root_path
    when :notifications
      path == notifications_path || (path.start_with?("/notifications/") && !path.start_with?("/notifications/waiting-for-credit"))
    when :waiting_for_credit
      path == waiting_credit_notifications_path
    when :webhooks
      path.start_with?("/webhooks")
    when :sms_template
      path.start_with?("/sms-template")
    when :stripe
      path.start_with?("/stripe")
    else
      false
    end
  end

  def integration_onboarding_steps(connection:, webhook_deliveries:, notifications:)
    [
      { label: Portal::Copy::ONBOARDING.fetch(:BUSINESS_READY), complete: true, path: nil },
      { label: Portal::Copy::ONBOARDING.fetch(:STRIPE_APP_LINKED), complete: connection.present?, path: stripe_install_path },
      { label: Portal::Copy::ONBOARDING.fetch(:API_KEY_VERIFIED), complete: connection&.api_key.present?, path: stripe_installation_path },
      { label: Portal::Copy::ONBOARDING.fetch(:WEBHOOK_URL_CREATED), complete: connection&.webhook_public_id.present?, path: stripe_installation_path },
      { label: Portal::Copy::ONBOARDING.fetch(:WEBHOOK_SECRET_CONFIGURED), complete: connection&.webhook_signing_secret.present?, path: stripe_installation_path },
      {
        label: Portal::Copy::ONBOARDING.fetch(:FIRST_WEBHOOK_RECEIVED),
        complete: StripeWebhookDeliveryRepository.for_business(current_business).exists?,
        path: root_path,
      },
      {
        label: Portal::Copy::ONBOARDING.fetch(:FIRST_SMS_SENT),
        complete: NotificationRepository.for_business(current_business).sent.exists?,
        path: notifications_path,
      },
    ]
  end
end
