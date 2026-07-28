# frozen_string_literal: true

require "rails_helper"

RSpec.describe StripeAppLinker, type: :service do
  let!(:business) { Business.create!(name: "Linker Biz", email: "linker@example.com", password: "password123") }
  let!(:connection) do
    business.create_stripe_connection!(
      stripe_account_id: "acct_old",
      api_key: "rk_test_old",
      webhook_signing_secret: "whsec_old",
    )
  end

  it "clears account credentials and rotates the webhook identifier when relinking" do
    old_webhook_public_id = connection.webhook_public_id
    raw_code, = StripeAppLinkCode.issue_for(business)

    described_class.call(account_id: "acct_new", link_code: raw_code)

    expect(connection.reload).to have_attributes(
      stripe_account_id: "acct_new",
      api_key: nil,
      webhook_signing_secret: nil,
    )
    expect(connection.webhook_public_id).not_to eq(old_webhook_public_id)
  end
end
