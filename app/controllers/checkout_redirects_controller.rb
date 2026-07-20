class CheckoutRedirectsController < ApplicationController
  skip_before_action :authenticate_business!
  skip_before_action :enforce_rate_limit!

  def success
    render plain: "Payment completed. Your SMS notification is being processed."
  end

  def cancel
    render plain: "Payment was cancelled."
  end
end
