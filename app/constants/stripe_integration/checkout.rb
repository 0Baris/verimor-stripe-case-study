module StripeIntegration
  module Checkout
    MINIMUM_AMOUNT_CENTS = 2500
    DEFAULT_CURRENCY = "try"
    DEFAULT_PRODUCT_NAME = "Test payment"
    DEFAULT_BASE_URL = "http://localhost:3000"
    PAYMENT_STATUS_PAID = "paid"
    SUCCESS_PATH = "/checkout/success"
    CANCEL_PATH = "/checkout/cancel"
  end
end
