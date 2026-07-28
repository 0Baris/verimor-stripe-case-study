# frozen_string_literal: true

require "rails_helper"

RSpec.describe BusinessRegistration, type: :service do
  it "maps a concurrent email unique-index race to the duplicate-email catalog error" do
    database_error = ActiveRecord::RecordNotUnique.new("duplicate email")
    result = double("PG result")
    allow(result).to receive(:error_field)
      .with(PG::Result::PG_DIAG_CONSTRAINT_NAME)
      .and_return("index_businesses_on_lower_email")
    allow(database_error).to receive(:cause).and_return(
      double("PG unique violation", result:),
    )
    allow(BusinessRepository).to receive(:find_by_email).and_return(nil)
    allow(BusinessRepository).to receive(:create!).and_raise(database_error)

    expect {
      described_class.call(
        name: "Concurrent Business",
        email: "race@example.com",
        sms_sender_name: "RACE",
        password: "Strong1!",
      )
    }.to raise_error(DomainException) { |error|
      expect(error.code).to eq(Auth::ErrorCode::EMAIL_ALREADY_REGISTERED)
    }
  end
end
