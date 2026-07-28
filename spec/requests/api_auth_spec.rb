require "rails_helper"

RSpec.describe "API JWT authentication", type: :request do
  let(:password) { "StrongPassword1!" }
  let!(:business) do
    Business.create!(
      name: "API Business",
      email: "api@example.com",
      sms_sender_name: "API",
      password:,
    )
  end

  it "registers with the shared Business validation and returns a JWT" do
    post "/api/v1/auth/register", params: {
      business: {
        name: "New API Business",
        email: "new-api@example.com",
        sms_sender_name: "NEWAPI",
        password:,
      },
    }, as: :json

    expect(response).to have_http_status(:created)
    expect(response.parsed_body).to include("token_type" => "Bearer", "expires_in" => 7200)
    expect(ApiToken.authenticate(response.parsed_body.fetch("access_token"))).to have_attributes(email: "new-api@example.com")
  end

  it "returns a generic credential error for an invalid API login" do
    post "/api/v1/auth/login", params: { email: business.email, password: "wrong" }, as: :json

    expect(response).to have_http_status(:unauthorized)
    expect(response.parsed_body.dig("error", "code")).to eq(Auth::ErrorCode::INVALID_CREDENTIALS)
  end

  it "uses the JWT for /me and rejects missing or invalid tokens" do
    get "/api/v1/auth/me"
    expect(response).to have_http_status(:unauthorized)

    get "/api/v1/auth/me", headers: api_headers_for(business)
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig("business", "public_id")).to eq(business.public_id)

    get "/api/v1/auth/me", headers: { "Authorization" => "Bearer invalid" }
    expect(response).to have_http_status(:unauthorized)
  end

  it "keeps notification reads Business-scoped when using a JWT" do
    other_business = Business.create!(name: "Other API Business")
    own_notification = Notification.create!(business:, stripe_event_id: "evt_own", stripe_payment_intent_id: "pi_own")
    foreign_notification = Notification.create!(business: other_business, stripe_event_id: "evt_foreign", stripe_payment_intent_id: "pi_foreign")

    get "/api/v1/notifications", headers: api_headers_for(business)
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.fetch("notifications").map { |item| item.fetch("id") }).to contain_exactly(own_notification.id)

    get "/api/v1/notifications/#{foreign_notification.id}", headers: api_headers_for(business)
    expect(response).to have_http_status(:not_found)
  end
end
