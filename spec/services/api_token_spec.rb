require "rails_helper"

RSpec.describe ApiToken do
  let(:business) { Business.create!(name: "JWT Business") }

  around do |example|
    previous_secret = ENV["JWT_SECRET"]
    ENV["JWT_SECRET"] = "jwt-test-secret"
    example.run
  ensure
    ENV["JWT_SECRET"] = previous_secret
  end

  it "issues and authenticates a two-hour Business token" do
    token = described_class.issue(business)
    payload, = JWT.decode(token, ENV.fetch("JWT_SECRET"), true, algorithm: "HS256")

    expect(described_class.authenticate(token)).to eq(business)
    expect(payload).to include(
      "sub" => business.public_id,
      "iss" => Auth::ApiToken::ISSUER,
      "aud" => Auth::ApiToken::AUDIENCE,
    )
    expect(payload.fetch("exp") - payload.fetch("iat")).to eq(Auth::ApiToken::TTL.to_i)
  end

  it "rejects expired, wrong-audience, and malformed tokens" do
    base_payload = { sub: business.public_id, iss: Auth::ApiToken::ISSUER, iat: Time.current.to_i }
    expired = JWT.encode(base_payload.merge(aud: Auth::ApiToken::AUDIENCE, exp: 1.minute.ago.to_i), ENV.fetch("JWT_SECRET"), "HS256")
    wrong_audience = JWT.encode(base_payload.merge(aud: "other", exp: 1.hour.from_now.to_i), ENV.fetch("JWT_SECRET"), "HS256")

    expect(described_class.authenticate(expired)).to be_nil
    expect(described_class.authenticate(wrong_audience)).to be_nil
    expect(described_class.authenticate("not-a-jwt")).to be_nil
  end

  it "fails clearly when the JWT secret is not configured" do
    ENV.delete("JWT_SECRET")
    allow(Rails.application.credentials).to receive(:jwt_secret).and_return(nil)

    expect { described_class.validate_configuration! }
      .to raise_error(ApiToken::ConfigurationError, "JWT_SECRET must be configured")
  end
end
