require "rails_helper"

RSpec.describe SmsSenderFactory do
  let!(:business) { Business.create!(name: "Factory SMS Business") }
  let!(:notification) do
    business.notifications.create!(
      stripe_event_id: "evt_factory_sms",
      stripe_payment_intent_id: "pi_factory_sms",
      customer_phone: "+905551112233",
      message_body: "Ödeme",
    )
  end

  it "uses the simulated Verimor sender" do
    expect(VerimorSmsSender).to receive(:call).with(
      notification:,
      idempotency_key: "notification:#{notification.id}",
    ).and_return(SmsProvider::Result.new(provider_message_id: "mock-1", duplicate?: false))

    described_class.call(notification:, idempotency_key: "notification:#{notification.id}")
  end
end
