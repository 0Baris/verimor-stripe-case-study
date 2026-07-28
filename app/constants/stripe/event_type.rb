module Stripe
  module EventType
    CHECKOUT_SESSION_COMPLETED = "checkout.session.completed"
    CHECKOUT_SESSION_EXPIRED = "checkout.session.expired"
    PAYMENT_INTENT_SUCCEEDED = "payment_intent.succeeded"
    PAYMENT_INTENT_PAYMENT_FAILED = "payment_intent.payment_failed"
    CHARGE_REFUNDED = "charge.refunded"
    ACCOUNT_APPLICATION_DEAUTHORIZED = "account.application.deauthorized"
    PAID = StripeIntegration::Checkout::PAYMENT_STATUS_PAID
    SMS_PAYMENT_SUCCEEDED = "payment_succeeded"
  end
end
