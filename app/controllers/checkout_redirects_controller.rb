class CheckoutRedirectsController < ApplicationController

  def success
    render plain: "Payment completed. Your SMS notification is being processed."
  end

  def cancel
    render plain: "Payment was cancelled."
  end
end
