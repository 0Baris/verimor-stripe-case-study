# frozen_string_literal: true

require "rails_helper"

RSpec.describe StripeCredentialVerifier do
  let(:account) { Struct.new(:id).new("acct_verify") }
  let(:accounts) { instance_double("StripeAccounts", retrieve_current: account) }
  let(:v1) { instance_double("StripeV1", accounts:) }
  let(:client) { instance_double(Stripe::StripeClient, v1:) }

  before do
    allow(Stripe::StripeClient).to receive(:new).with("rk_test_valid").and_return(client)
  end

  it "verifies a restricted key against the connected account" do
    expect(described_class.call(api_key: "rk_test_valid", stripe_account_id: "acct_verify")).to eq(account)
    expect(accounts).to have_received(:retrieve_current)
  end

  it "rejects malformed keys before calling Stripe" do
    expect {
      described_class.call(api_key: "sk_test_not_restricted", stripe_account_id: "acct_verify")
    }.to raise_error(DomainException) { |error|
      expect(error.code).to eq(StripeIntegration::ErrorCode::API_KEY_INVALID)
    }
    expect(Stripe::StripeClient).not_to have_received(:new)
  end

  it "rejects an account mismatch" do
    mismatched = Struct.new(:id).new("acct_other")
    allow(accounts).to receive(:retrieve_current).and_return(mismatched)

    expect {
      described_class.call(api_key: "rk_test_valid", stripe_account_id: "acct_verify")
    }.to raise_error(DomainException) { |error|
      expect(error.code).to eq(StripeIntegration::ErrorCode::API_KEY_ACCOUNT_MISMATCH)
    }
  end
end
