class StripeWebhookProcessor
  Result = Struct.new(:accepted?, :duplicate?, :ignored?, :error_key, keyword_init: true)

  def self.call(event)
    new(event).call
  end

  def initialize(event)
    @event = event
  end

  def call
    return accepted_ignored unless checkout_completed?
    return accepted_ignored unless session.payment_status == Stripe::EventType::PAID

    business = Business.find_by(public_id: session.metadata["business_id"])
    raise StripeIntegration::Errors.unknown_webhook_business unless business
    raise StripeIntegration::Errors.unknown_webhook_business unless account_matches?(business)

    template = business.sms_templates.find_by(event_type: :payment_succeeded, active: true)
    return accepted_ignored unless template

    phone = session.customer_details&.phone
    return accepted_ignored if phone.blank?

    create_notification(business, template, phone)
  end

  private

  def checkout_completed?
    @event.type == Stripe::EventType::CHECKOUT_SESSION_COMPLETED
  end

  def session
    @event.data.object
  end

  def account_matches?(business)
    connection = business.stripe_connection
    connection.present? && @event.account.present? && connection.stripe_account_id == @event.account
  end

  def create_notification(business, template, phone)
    notification = Notification.transaction do
      business.notifications.create!(
        stripe_event_id: @event.id,
        stripe_payment_intent_id: session.payment_intent,
        customer_phone: phone,
        amount_cents: session.amount_total,
        currency: session.currency.to_s.upcase,
        sender: business.sms_sender_name,
        message_body: render_message(template.body),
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
    notification.with_lock do
      return if notification.sms_enqueued_at.present?

      job_id = SendSmsJob.perform_async(notification.id)
      notification.update!(sms_enqueued_at: Time.current, sms_job_id: job_id)
    end
  end

  def duplicate_notification_for(business)
    business.notifications.find_by(stripe_event_id: @event.id) ||
      business.notifications.find_by(stripe_payment_intent_id: session.payment_intent)
  end

  def render_message(template_body)
    amount = format("%.2f", session.amount_total.to_i / 100.0)
    template_body.gsub("{tutar}", "#{amount} #{session.currency.to_s.upcase}")
  end

  def accepted_ignored
    Result.new(accepted?: true, duplicate?: false, ignored?: true)
  end

end
