require "rails_helper"

RSpec.describe "Checkout redirects", type: :request do
  it "serves the success return URL without authentication" do
    get "/checkout/success"

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Payment completed")
  end

  it "serves the cancellation return URL without authentication" do
    get "/checkout/cancel"

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Payment was cancelled")
  end
end
