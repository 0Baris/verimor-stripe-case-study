# frozen_string_literal: true

require "rails_helper"

RSpec.describe SendSmsJob, type: :job do
  let!(:business) { Business.create!(name: "SMS Job Biz", sms_sender_name: "SMSJOB", demo_credits: 100) }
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
    described_class.new.perform(business.id, notification.id)

    expect(notification.reload).to be_sent
    expect(notification.attempts).to eq(1)
    expect(notification.provider_message_id).to start_with("mock_#{notification.id}_")
    expect(notification.credit_consumed_at).to be_present
    expect(business.reload.demo_credits).to eq(99)
  end

  it "keeps a queued waiting notification waiting until the worker starts" do
    notification.update!(status: :waiting_for_credit, failure_reason: nil)

    described_class.new.perform(business.id, notification.id)

    expect(notification.reload).to be_sent
    expect(notification.attempts).to eq(1)
    expect(business.reload.demo_credits).to eq(99)
  end

  it "fails without calling the provider when demo credit is exhausted" do
    business.update!(demo_credits: 0)
    expect(SmsSenderFactory).not_to receive(:call)

    described_class.new.perform(business.id, notification.id)

    expect(notification.reload).to be_waiting_for_credit
    expect(notification.failure_reason).to eq(Notifications::ErrorCode::INSUFFICIENT_DEMO_CREDITS)
    expect(notification.attempts).to eq(0)
  end

  it "does not consume another credit when a retry reuses the notification" do
    described_class.new.perform(business.id, notification.id)
    first_balance = business.reload.demo_credits

    notification.update!(status: :pending)
    described_class.new.perform(business.id, notification.id)

    expect(business.reload.demo_credits).to eq(first_balance)
  end

  it "never sends the 101st SMS when only one hundred credits exist" do
    business.update!(demo_credits: 100)
    notifications = 101.times.map do |index|
      business.notifications.create!(
        stripe_event_id: "evt_credit_#{index}",
        stripe_event_type: Stripe::EventType::CHECKOUT_SESSION_COMPLETED,
        stripe_resource_id: "cs_credit_#{index}",
        stripe_payment_intent_id: "pi_credit_#{index}",
        customer_phone: "+9055511122#{format('%02d', index)}",
        amount_cents: 1250,
        currency: "TRY",
        sender: "SMSJOB",
        message_body: "Ödeme: {tutar}",
      )
    end
    allow(SmsSenderFactory).to receive(:call).and_call_original

    notifications.each { |item| described_class.new.perform(business.id, item.id) }

    expect(SmsSenderFactory).to have_received(:call).exactly(100).times
    expect(business.reload.demo_credits).to eq(0)
    expect(notifications.last.reload).to have_attributes(
      status: "waiting_for_credit",
      failure_reason: Notifications::ErrorCode::INSUFFICIENT_DEMO_CREDITS,
      attempts: 0,
    )
  end

  it "does not send a second SMS for the same idempotency key" do
    first = MockSmsSender.call(notification:, idempotency_key: "notification:#{notification.id}")
    second = MockSmsSender.call(notification:, idempotency_key: "notification:#{notification.id}")

    expect(second).to have_attributes(provider_message_id: first.provider_message_id, duplicate?: true)
  end

  it "claims only one send lock for a notification" do
    job = described_class.new
    lock = job.send(:acquire_send_lock, notification.id)

    expect(job.send(:acquire_send_lock, notification.id)).to be_nil

    job.send(:release_send_lock, lock)
    expect(job.send(:acquire_send_lock, notification.id)).to be_present
  ensure
    job&.send(:release_send_lock, lock) if lock
  end

  it "retries lock contention without consuming credit" do
    job = described_class.new
    lock = job.send(:acquire_send_lock, notification.id)

    expect {
      job.perform(business.id, notification.id)
    }.to raise_error(SmsProvider::TemporaryError, Sms::Provider::SEND_LOCK_UNAVAILABLE)
    expect(business.reload.demo_credits).to eq(100)
    expect(notification.reload.credit_consumed_at).to be_nil
  ensure
    job&.send(:release_send_lock, lock) if lock
  end

  it "re-raises transient provider errors for Sidekiq retry" do
    allow(MockSmsSender).to receive(:call).and_raise(SmsProvider::TemporaryError, "provider timeout")

    expect { described_class.new.perform(business.id, notification.id) }
      .to raise_error(SmsProvider::TemporaryError, "provider timeout")

    expect(notification.reload).to be_pending
    expect(notification.attempts).to eq(1)
  end

  it "re-raises provider rate limit errors for Sidekiq retry" do
    allow(MockSmsSender).to receive(:call).and_raise(SmsProvider::RateLimitedError, "provider throttled")

    expect { described_class.new.perform(business.id, notification.id) }
      .to raise_error(SmsProvider::RateLimitedError, "provider throttled")

    expect(notification.reload).to be_pending
  end

  it "turns an adapter timeout into a retryable error" do
    allow(SmsProvider).to receive(:timeout_seconds).and_return(0.01)
    allow(MockSmsSender).to receive(:call) { sleep 0.1 }

    expect { described_class.new.perform(business.id, notification.id) }.to raise_error(Timeout::Error)

    expect(notification.reload).to be_pending
    expect(notification.attempts).to eq(1)
  end

  it "marks permanent provider errors failed without retrying" do
    allow(MockSmsSender).to receive(:call).and_raise(SmsProvider::PermanentError, "invalid sender")

    expect { described_class.new.perform(business.id, notification.id) }.not_to raise_error

    expect(notification.reload).to be_failed
    expect(notification.failure_reason).to eq(Sms::Errors.delivery_failed.message)
    expect(notification.attempts).to eq(1)
  end

  it "marks the notification failed after Sidekiq retries are exhausted" do
    described_class.handle_retries_exhausted(
      { "args" => [ business.id, notification.id ] },
      SmsProvider::TemporaryError.new("provider timeout"),
    )

    expect(notification.reload).to be_failed
    expect(notification.failure_reason).to eq(
      Sms::Errors.retries_exhausted(error_class: SmsProvider::TemporaryError.name).message,
    )
  end
end
