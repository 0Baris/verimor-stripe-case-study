class StripeWebhookProcessor
  Result = Struct.new(:accepted?, :duplicate?, :ignored?, :processing_reason, keyword_init: true)

  def self.call(event, connection: nil)
    new(event, connection:).call
  end

  def initialize(event, connection: nil)
    @event = event
    @connection = connection
  end

  def call
    return process_deauthorized if deauthorized?

    template_event_type = Stripe::WebhookEvent::TEMPLATE_EVENT_TYPES[@event.type]
    return accepted_ignored(reason: Notifications::ProcessingReason::UNSUPPORTED_EVENT) unless template_event_type

    business = @connection&.business
    raise StripeIntegration::Errors.unknown_webhook_business unless business
    return accepted_ignored(reason: Notifications::ProcessingReason::PAYMENT_UNPAID) if unpaid_checkout?

    template = SmsTemplateRepository.find_by_event_type(
      business:,
      event_type: template_event_type,
    )
    return accepted_ignored(reason: Notifications::ProcessingReason::SMS_DISABLED) unless template&.active?

    phone = customer_phone
    return accepted_ignored(reason: Notifications::ProcessingReason::PHONE_MISSING) if phone.blank?

    create_notification(business, template, template_event_type, phone)
  end

  private

  def deauthorized?
    @event.type == Stripe::EventType::ACCOUNT_APPLICATION_DEAUTHORIZED
  end

  def process_deauthorized
    connection = @connection
    raise StripeIntegration::Errors.unknown_account unless connection

    StripeConnectionRepository.update!(
      business: connection.business,
      connection:,
      attributes: { uninstalled_at: Time.current },
    )
    accepted_ignored(reason: Notifications::ProcessingReason::ACCOUNT_DEAUTHORIZED)
  end

  def unpaid_checkout?
    @event.type == Stripe::EventType::CHECKOUT_SESSION_COMPLETED &&
      read(resource, :payment_status) != StripeIntegration::Checkout::PAYMENT_STATUS_PAID
  end

  def resource
    @event.data.object
  end

  def create_notification(business, template, template_event_type, phone)
    notification = NotificationRepository.transaction do
      NotificationRepository.create!(
        business:,
        attributes: {
          stripe_event_id: @event.id,
          stripe_event_type: @event.type,
          stripe_resource_id: resource_id,
          stripe_payment_intent_id: payment_intent_id || resource_id,
          customer_phone: phone,
          amount_cents: amount_cents,
          currency: currency,
          sender: business.sms_sender_name,
          message_body: render_message(template.body),
        },
      )
    end
    enqueue_sms(notification)

    Result.new(accepted?: true, duplicate?: false, ignored?: false)
  rescue ActiveRecord::RecordNotUnique
    notification = duplicate_notification_for(business)
    raise StripeIntegration::Errors.webhook_payment_conflict unless notification

    enqueue_sms(notification)
    Result.new(accepted?: true, duplicate?: true, ignored?: false)
  end

  def enqueue_sms(notification)
    NotificationRepository.reconcile_unstarted_pending_for_credit!(notification.business)
    return if notification.reload.waiting_for_credit?

    NotificationRepository.with_lock(business: notification.business, notification:) do
      return if notification.sms_enqueued_at.present?

      NotificationRepository.update!(
        business: notification.business,
        notification:,
        attributes: { status: :waiting_for_credit, failure_reason: nil },
      )
      job_id = SendSmsJob.perform_async(notification.business_id, notification.id)
      NotificationRepository.update!(
        business: notification.business,
        notification:,
        attributes: { sms_enqueued_at: Time.current, sms_job_id: job_id },
      )
    end
  end

  def duplicate_notification_for(business)
    NotificationRepository.find_duplicate(
      business:,
      event_type: @event.type,
      resource_id:,
      event_id: @event.id,
    )
  end

  def resource_id
    read(resource, :id).presence || @event.id
  end

  def payment_intent_id
    candidate = read(resource, :payment_intent)
    candidate.respond_to?(:id) ? candidate.id : candidate
  end

  def customer_phone
    details = read(resource, :customer_details)
    phone = read(details, :phone)
    return phone if phone.present?

    billing_details = read(resource, :billing_details)
    phone = read(billing_details, :phone)
    return phone if phone.present?

    phone = phone_from(read(resource, :payment_method))
    return phone if phone.present?

    phone = phone_from(read(read(resource, :last_payment_error), :payment_method))
    return phone if phone.present?

    charges = read(resource, :charges)
    first_charge = read(charges, :data)&.first
    phone = read(read(first_charge, :billing_details), :phone)
    return phone if phone.present?

    previous_notification_phone
  end

  def previous_notification_phone
    return if payment_intent_id.blank?

    return unless @connection&.business

    NotificationRepository.payment_phone(
      business: @connection.business,
      payment_intent_id:,
    )
  end

  def phone_from(payment_method)
    read(read(payment_method, :billing_details), :phone)
  end

  def amount_cents
    read(resource, :amount_total) || read(resource, :amount) || read(resource, :amount_refunded)
  end

  def currency
    read(resource, :currency).to_s.upcase
  end

  def render_message(template_body)
    amount = format("%.2f", amount_cents.to_i / 100.0)
    template_body.gsub(Sms::Template::AMOUNT_PLACEHOLDER, "#{amount} #{currency}")
  end

  def read(object, attribute)
    return nil if object.nil?
    return object.public_send(attribute) if object.respond_to?(attribute)
    return object[attribute] if object.respond_to?(:[]) && object.respond_to?(:key?) && object.key?(attribute)
    return object[attribute.to_s] if object.respond_to?(:[]) && object.respond_to?(:key?) && object.key?(attribute.to_s)

    nil
  end

  def accepted_ignored(reason:)
    Result.new(accepted?: true, duplicate?: false, ignored?: true, processing_reason: reason)
  end
end
