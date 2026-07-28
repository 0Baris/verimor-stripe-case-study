module Sms
  module Template
      AMOUNT_PLACEHOLDER = "{tutar}"
      PAYMENT_SUCCEEDED = :payment_succeeded
    EVENT_TYPES = {
      payment_succeeded: 0,
      checkout_expired: 1,
      payment_failed: 2,
      payment_refunded: 3,
    }.freeze
    DEFAULT_BODIES = {
      payment_succeeded: "Ödemeniz alındı: #{AMOUNT_PLACEHOLDER}",
      checkout_expired: "Ödeme oturumunuzun süresi doldu: #{AMOUNT_PLACEHOLDER}",
      payment_failed: "Ödemeniz gerçekleştirilemedi: #{AMOUNT_PLACEHOLDER}",
      payment_refunded: "Ödemeniz iade edildi: #{AMOUNT_PLACEHOLDER}",
    }.freeze
    EVENT_DESCRIPTIONS = {
      payment_succeeded: "Checkout ödemesi başarıyla tamamlandığında gönderilir.",
      checkout_expired: "Checkout oturumu süresi dolduğunda gönderilir.",
      payment_failed: "PaymentIntent başarısız olduğunda gönderilir.",
      payment_refunded: "Ödeme iade edildiğinde gönderilir.",
    }.freeze
  end
end
