# frozen_string_literal: true

require "rails_helper"

RSpec.describe "API rate limits", type: :request do
  let(:ip_headers) { { "REMOTE_ADDR" => "198.51.100.10" } }

  before do
    stub_const("ApiRateLimiter::REGISTRATION", { limit: 1, period: 1.minute }.freeze)
    stub_const("ApiRateLimiter::TOKEN", { limit: 1, period: 1.minute }.freeze)
  end

  it "limits Business registration by IP with the standard error envelope and headers" do
    post "/api/v1/businesses", params: { business: { name: "First" } }, headers: ip_headers
    post "/api/v1/businesses", params: { business: { name: "Second" } }, headers: ip_headers

    expect(response).to have_http_status(:too_many_requests)
    expect(response.parsed_body).to eq(
      "error" => { "code" => RateLimit::ErrorCode::EXCEEDED, "message" => RateLimit::Errors.exceeded.message, "details" => nil },
    )
    expect(response.headers).to include("Retry-After", "RateLimit-Limit", "RateLimit-Remaining", "RateLimit-Reset")
  end

  it "limits OAuth token exchange by IP" do
    business = Business.create!(name: "Rate Limited OAuth")
    application = business.create_oauth_application!(
      name: "Rate Limited OAuth client", redirect_uri: "urn:ietf:wg:oauth:2.0:oob", scopes: "api",
    )
    payload = { grant_type: "client_credentials", client_id: application.uid, client_secret: application.secret }

    post "/api/v1/oauth/token", params: payload, headers: ip_headers
    post "/api/v1/oauth/token", params: payload, headers: ip_headers

    expect(response).to have_http_status(:too_many_requests)
    expect(response.parsed_body).to eq(
      "error" => { "code" => RateLimit::ErrorCode::EXCEEDED, "message" => RateLimit::Errors.exceeded.message, "details" => nil },
    )
  end

  it "limits protected requests by Business instead of IP" do
    stub_const("ApiRateLimiter::BUSINESS", { limit: 1, period: 1.minute }.freeze)
    business = Business.create!(name: "Rate Limited Business")
    application = business.create_oauth_application!(
      name: "Rate Limited Business client", redirect_uri: "urn:ietf:wg:oauth:2.0:oob", scopes: "api",
    )
    token = Doorkeeper::AccessToken.create!(application:, scopes: "api", expires_in: 1.hour)
    headers = ip_headers.merge("Authorization" => "Bearer #{token.token}")

    get "/api/v1/notifications", headers: headers
    get "/api/v1/notifications", headers: headers

    expect(response).to have_http_status(:too_many_requests)

    other_business = Business.create!(name: "Other Rate Limited Business")
    other_application = other_business.create_oauth_application!(
      name: "Other Rate Limited Business client", redirect_uri: "urn:ietf:wg:oauth:2.0:oob", scopes: "api",
    )
    other_token = Doorkeeper::AccessToken.create!(application: other_application, scopes: "api", expires_in: 1.hour)

    get "/api/v1/notifications", headers: ip_headers.merge("Authorization" => "Bearer #{other_token.token}")

    expect(response).to have_http_status(:ok)
  end

  it "does not rate limit the Stripe webhook endpoint" do
    event = Struct.new(:id, :type, :account, :data).new(
      "evt_webhook", "invoice.paid", nil, Struct.new(:object).new({}),
    )
    allow(Stripe::Webhook).to receive(:construct_event).and_return(event)
    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with("STRIPE_WEBHOOK_SECRET").and_return("whsec_test")

    expect(ApiRateLimiter).not_to receive(:consume)

    post "/api/v1/webhooks/stripe", params: { id: "evt_webhook" }.to_json,
      headers: { "CONTENT_TYPE" => "application/json", "Stripe-Signature" => "t=1,v1=test" }

    expect(response).to have_http_status(:accepted)
  end
end
