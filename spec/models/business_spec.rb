require "rails_helper"

RSpec.describe Business, type: :model do
  it "creates one active default payment-success SMS template" do
    business = described_class.create!(name: "Default Template Business")

    expect(business.sms_templates.payment_succeeded).to contain_exactly(
      have_attributes(body: SmsTemplate::DEFAULT_PAYMENT_SUCCEEDED_BODY, active: true),
    )
  end
end
