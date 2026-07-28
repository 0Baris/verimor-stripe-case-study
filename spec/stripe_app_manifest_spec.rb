# frozen_string_literal: true

require "rails_helper"
require "json"

RSpec.describe "Stripe App manifest" do
  let(:manifest) { JSON.parse(Rails.root.join("stripe-app/verimor-sms/stripe-app.json").read) }

  it "keeps the UI extension and restricted API key settings" do
    expect(manifest).to include(
      "id" => "verimor-testing",
      "distribution_type" => "private",
      "sandbox_install_compatible" => true,
      "stripe_api_access_type" => "restricted_api_key",
    )
    expect(manifest.fetch("ui_extension").fetch("views").map { |view| view.fetch("component") }).to include(
      "Home", "Customers", "CustomerDetails"
    )
    expect(manifest.fetch("permissions").map { |permission| permission.fetch("permission") }).to include(
      "event_read", "checkout_session_read", "connected_account_read", "checkout_session_write",
      "payment_intent_write", "product_write", "plan_write"
    )
  end

  it "does not include OAuth-only configuration" do
    expect(manifest).not_to have_key("allowed_redirect_uris")
    expect(manifest.to_json).not_to include("YOUR_TUNNEL_DOMAIN", "localhost", "oauth")
  end

  it "provides backend and portal URLs through manifest constants" do
    expect(manifest.fetch("constants")).to include("API_BASE", "PORTAL_BASE")

    home_source = Rails.root.join("stripe-app/verimor-sms/src/views/Home.tsx").read
    expect(home_source).to include("environment.constants.API_BASE", "environment.constants.PORTAL_BASE")
    expect(home_source).not_to include("const BACKEND_URL", "http://localhost")
  end
end
