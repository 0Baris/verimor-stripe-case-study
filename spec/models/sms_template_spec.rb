require "rails_helper"

RSpec.describe SmsTemplate, type: :model do
  it "rejects a payment template without the required amount placeholder" do
    business = Business.create!(name: "Invalid Template Business")
    template = described_class.new(
      business:,
      event_type: :payment_succeeded,
      body: "Ödemeniz alındı",
    )

    expect(template).not_to be_valid
    expect(template.errors).to be_of_kind(:body, :invalid)
  end
end
