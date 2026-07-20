# frozen_string_literal: true

require "rails_helper"

RSpec.describe SentryReporter do
  let!(:business) { Business.create!(name: "Sentry Biz") }
  let!(:notification) do
    business.notifications.create!(
      stripe_event_id: "evt_sentry",
      stripe_payment_intent_id: "pi_sentry",
      customer_phone: "+905551112233",
      amount_cents: 1250,
      message_body: "PII should not be a Sentry tag",
    )
  end

  it "captures with only safe business, notification, and event tags" do
    scope = double("Sentry scope")
    exception = SmsProvider::TemporaryError.new("provider timeout")

    allow(Rails).to receive(:env).and_return(ActiveSupport::StringInquirer.new("development"))
    allow(ENV).to receive(:[]).with("SENTRY_DSN").and_return("https://public@example.invalid/1")
    allow(Sentry).to receive(:with_scope).and_yield(scope)
    expect(scope).to receive(:set_tags).with(
      business_public_id: business.public_id,
      notification_id: notification.id,
      event_type: Stripe::EventType::SMS_PAYMENT_SUCCEEDED,
    )
    expect(Sentry).to receive(:capture_exception).with(exception)

    described_class.capture(exception, notification:, event_type: Stripe::EventType::SMS_PAYMENT_SUCCEEDED)
  end

  it "is silent in the test environment" do
    expect(Sentry).not_to receive(:with_scope)

    described_class.capture(StandardError.new("ignored"), notification:, event_type: Stripe::EventType::SMS_PAYMENT_SUCCEEDED)
  end
end
