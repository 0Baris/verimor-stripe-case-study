module PortalApiPayloads
  SENSITIVE_PAYLOAD_KEYS = /phone|email|name|message|metadata/i

  module_function

  def business(business)
    {
      id: business.id,
      public_id: business.public_id,
      name: business.name,
      email: business.email,
      sms_sender_name: business.sms_sender_name,
    }
  end

  def notification(notification, detail: false)
    payload = {
      id: notification.id,
      status: notification.status,
      stripe_payment_intent_id: notification.stripe_payment_intent_id,
      stripe_event_id: notification.stripe_event_id,
      stripe_event_type: notification.stripe_event_type,
      stripe_resource_id: notification.stripe_resource_id,
      amount_cents: notification.amount_cents,
      currency: notification.currency,
      sender: notification.sender,
      customer_phone: masked_phone(notification.customer_phone),
      sent_at: notification.sent_at,
      failure_reason: notification.failure_reason,
      attempts: notification.attempts,
      credit_consumed_at: notification.credit_consumed_at,
      sms_enqueued_at: notification.sms_enqueued_at,
      created_at: notification.created_at,
      updated_at: notification.updated_at,
    }
    payload[:provider_message_id] = notification.provider_message_id if detail
    payload
  end

  def template(template)
    {
      event_type: template.event_type,
      description: SmsTemplate.description_for(template.event_type),
      message: template.body,
      active: template.active,
    }
  end

  def webhook_delivery(delivery, detail: false)
    payload = {
      id: delivery.id,
      stripe_event_id: delivery.stripe_event_id,
      event_type: delivery.event_type,
      status: delivery.status,
      processing_error: delivery.processing_error,
      processed_at: delivery.processed_at,
      created_at: delivery.created_at,
      updated_at: delivery.updated_at,
    }
    payload[:payload] = sanitized_payload(delivery.raw_payload) if detail
    payload
  end

  def installation(connection, base_url:)
    {
      installed: connection.active?,
      stripe_account_id: masked_account_id(connection.stripe_account_id),
      scope: connection.scope,
      livemode: connection.livemode,
      installed_at: connection.installed_at,
      uninstalled_at: connection.uninstalled_at,
      webhook_endpoint: "#{base_url.chomp('/')}#{connection.webhook_path}",
      api_key_configured: connection.api_key.present?,
      webhook_signing_secret_configured: connection.webhook_signing_secret.present?,
    }
  end

  def masked_phone(phone)
    return nil if phone.blank?

    "#{phone.first(3)}******#{phone.last(4)}"
  end

  def masked_account_id(account_id)
    return nil if account_id.blank?

    "#{account_id.first(5)}...#{account_id.last(4)}"
  end

  def sanitized_payload(raw_payload)
    redact(JSON.parse(raw_payload))
  rescue JSON::ParserError
    { raw_payload: "Geçersiz JSON" }
  end

  def redact(value)
    case value
    when Hash
      value.to_h { |key, item| [ key, key.to_s.match?(SENSITIVE_PAYLOAD_KEYS) ? "[REDACTED]" : redact(item) ] }
    when Array
      value.map { |item| redact(item) }
    else
      value
    end
  end
  private_class_method :redact
end
