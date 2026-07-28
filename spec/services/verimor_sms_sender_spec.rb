require "rails_helper"

RSpec.describe VerimorSmsSender do
  let!(:business) { Business.create!(name: "Verimor Sender Business") }
  let!(:notification) do
    business.notifications.create!(
      stripe_event_id: "evt_verimor_sender",
      stripe_payment_intent_id: "pi_verimor_sender",
      customer_phone: "+905551112233",
      message_body: "Ödeme",
    )
  end

  it "simulates Verimor with the existing mock transport" do
    result = described_class.call(notification:, idempotency_key: "notification:#{notification.id}")

    expect(result).to have_attributes(provider_message_id: start_with("mock_"), duplicate?: false)
  end
end
