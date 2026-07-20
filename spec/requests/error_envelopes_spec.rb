# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Domain error envelopes", type: :request do
  it "serializes a missing bearer token through the Auth catalog" do
    get "/api/v1/notifications"

    expect(response).to have_http_status(Auth::Errors.invalid_token.status)
    expect(response.parsed_body).to eq(
      "error" => {
        "code" => Auth::ErrorCode::INVALID_TOKEN,
        "message" => Auth::Errors.invalid_token.message,
        "details" => nil,
      },
    )
  end

  it "serializes an Auth catalog error through the single global handler" do
    post "/api/v1/businesses", params: { business: { name: "" } }

    expect(response).to have_http_status(Auth::Errors.validation_error.status)
    expect(response.parsed_body).to eq(
      "error" => {
        "code" => Auth::ErrorCode::VALIDATION_ERROR,
        "message" => Auth::Errors.validation_error.message,
        "details" => { "name" => [ "can't be blank" ] },
      },
    )
  end

  it "serializes an Sms catalog error with its catalog status" do
    business = Business.create!(name: "No Template", sms_sender_name: "NOTEMPLATE")
    application = business.create_oauth_application!(
      name: "No Template API client",
      redirect_uri: "urn:ietf:wg:oauth:2.0:oob",
      scopes: "api",
    )
    token = Doorkeeper::AccessToken.create!(application:, scopes: "api", expires_in: 1.hour)
    business.sms_templates.destroy_all

    get "/api/v1/sms-template", headers: { "Authorization" => "Bearer #{token.token}" }

    expect(response).to have_http_status(Sms::Errors.template_not_found.status)
    expect(response.parsed_body).to eq(
      "error" => {
        "code" => Sms::ErrorCode::TEMPLATE_NOT_FOUND,
        "message" => Sms::Errors.template_not_found.message,
        "details" => { "resource" => "sms_template" },
      },
    )
  end
end
