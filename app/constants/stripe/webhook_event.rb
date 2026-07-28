module Stripe
  module WebhookEvent
    TEMPLATE_EVENT_TYPES = {
      EventType::CHECKOUT_SESSION_COMPLETED => :payment_succeeded,
      EventType::CHECKOUT_SESSION_EXPIRED => :checkout_expired,
      EventType::PAYMENT_INTENT_PAYMENT_FAILED => :payment_failed,
      EventType::CHARGE_REFUNDED => :payment_refunded,
    }.freeze
  end
end
