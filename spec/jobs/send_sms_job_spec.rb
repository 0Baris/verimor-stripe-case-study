# frozen_string_literal: true

require "rails_helper"

RSpec.describe SendSmsJob, type: :job do
  let!(:business) { Business.create!(name: "SMS Job Biz", sms_sender_name: "SMSJOB") }
  let!(:notification) do
    business.notifications.create!(
      stripe_event_id: "evt_sms_job",
      stripe_payment_intent_id: "pi_sms_job",
      customer_phone: "+905551112233",
      amount_cents: 1250,
      currency: "TRY",
      sender: "SMSJOB",
      message_body: "Ödemeniz alındı",
    )
  end

  it "uses Sidekiq's five-retry policy" do
    expect(described_class.get_sidekiq_options["retry"]).to eq(5)
  end

  it "sends the pending notification and marks it sent" do
    described_class.new.perform(notification.id)

    expect(notification.reload).to be_sent
    expect(notification.attempts).to eq(1)
    expect(notification.provider_message_id).to start_with("mock_#{notification.id}_")
  end

  it "does not send a second SMS for the same idempotency key" do
    first = MockSmsSender.call(notification:, idempotency_key: "notification:#{notification.id}")
    second = MockSmsSender.call(notification:, idempotency_key: "notification:#{notification.id}")

    expect(second).to have_attributes(provider_message_id: first.provider_message_id, duplicate?: true)
  end

  it "re-raises transient provider errors for Sidekiq retry" do
    allow(MockSmsSender).to receive(:call).and_raise(SmsProvider::TemporaryError, "provider timeout")

    expect { described_class.new.perform(notification.id) }
      .to raise_error(SmsProvider::TemporaryError, "provider timeout")

    expect(notification.reload).to be_pending
    expect(notification.attempts).to eq(1)
  end

  it "re-raises provider rate limit errors for Sidekiq retry" do
    allow(MockSmsSender).to receive(:call).and_raise(SmsProvider::RateLimitedError, "provider throttled")

    expect { described_class.new.perform(notification.id) }
      .to raise_error(SmsProvider::RateLimitedError, "provider throttled")

    expect(notification.reload).to be_pending
  end

  it "turns an adapter timeout into a retryable error" do
    allow(SmsProvider).to receive(:timeout_seconds).and_return(0.01)
    allow(MockSmsSender).to receive(:call) { sleep 0.1 }

    expect { described_class.new.perform(notification.id) }.to raise_error(Timeout::Error)

    expect(notification.reload).to be_pending
    expect(notification.attempts).to eq(1)
  end

  it "marks permanent provider errors failed without retrying" do
    allow(MockSmsSender).to receive(:call).and_raise(SmsProvider::PermanentError, "invalid sender")

    expect { described_class.new.perform(notification.id) }.not_to raise_error

    expect(notification.reload).to be_failed
    expect(notification.failure_reason).to eq(Sms::Errors.delivery_failed(reason: "invalid sender").message)
    expect(notification.attempts).to eq(1)
  end

  it "marks the notification failed after Sidekiq retries are exhausted" do
    described_class.handle_retries_exhausted(
      { "args" => [ notification.id ] },
      SmsProvider::TemporaryError.new("provider timeout"),
    )

    expect(notification.reload).to be_failed
    expect(notification.failure_reason).to eq(
      Sms::Errors.retries_exhausted(error_class: SmsProvider::TemporaryError.name).message,
    )
  end
end
