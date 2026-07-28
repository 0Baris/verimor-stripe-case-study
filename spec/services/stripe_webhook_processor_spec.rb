# frozen_string_literal: true

require "rails_helper"

RSpec.describe StripeWebhookProcessor, type: :service do
  let!(:business) { Business.create!(name: "Event Processor Biz", sms_sender_name: "EVENT", demo_credits: 20) }
  let!(:connection) do
    business.create_stripe_connection!(stripe_account_id: "acct_processor", scope: "restricted_api_key")
  end

  def stripe_event(type, resource)
    Struct.new(:id, :type, :account, :data).new(
      "evt_#{type.tr('.', '_')}_#{SecureRandom.hex(3)}", type, nil, Struct.new(:object).new(resource),
    )
  end

  def resource(id:, payment_intent: nil, amount: 1250, phone: "+905305551111", payment_status: nil)
    Struct.new(
      :id, :payment_intent, :amount_total, :amount, :amount_refunded, :currency,
      :customer_details, :billing_details, :charges, :payment_status, :payment_method,
    ).new(
      id, payment_intent, amount, amount, amount, "try",
      Struct.new(:phone).new(phone), nil, nil, payment_status, nil,
    )
  end

  it "creates an SMS notification for each supported event type" do
    events = [
      [ Stripe::EventType::CHECKOUT_SESSION_COMPLETED, resource(id: "cs_1", payment_intent: "pi_1", payment_status: Stripe::EventType::PAID) ],
      [ Stripe::EventType::CHECKOUT_SESSION_EXPIRED, resource(id: "cs_2", payment_intent: "pi_2") ],
      [ Stripe::EventType::PAYMENT_INTENT_PAYMENT_FAILED, resource(id: "pi_3") ],
      [ Stripe::EventType::CHARGE_REFUNDED, resource(id: "ch_4", payment_intent: "pi_4") ],
    ]

    events.each { |type, payload| described_class.call(stripe_event(type, payload), connection:) }

    expect(business.notifications.pluck(:stripe_event_type)).to contain_exactly(*events.map(&:first))
    expect(business.notifications.pluck(:message_body)).to include(
      "Ödemeniz alındı: 12.50 TRY",
      "Ödeme oturumunuzun süresi doldu: 12.50 TRY",
      "Ödemeniz gerçekleştirilemedi: 12.50 TRY",
      "Ödemeniz iade edildi: 12.50 TRY",
    )
  end

  it "logs an unsupported event without creating a notification" do
    result = described_class.call(
      stripe_event(Stripe::EventType::PAYMENT_INTENT_SUCCEEDED, resource(id: "pi_unsupported")),
      connection:,
    )

    expect(result).to be_ignored
    expect(result.processing_reason).to eq("unsupported_event")
    expect(business.notifications).to be_empty
  end

  it "does not create an SMS notification for an inactive event template" do
    business.sms_templates.payment_failed.first.update!(active: false)

    result = described_class.call(
      stripe_event(Stripe::EventType::PAYMENT_INTENT_PAYMENT_FAILED, resource(id: "pi_disabled")),
      connection:,
    )

    expect(result).to be_ignored
    expect(result.processing_reason).to eq("sms_disabled")
    expect(business.notifications).to be_empty
  end

  it "marks a new notification waiting for credit before enqueueing a job" do
    business.update!(demo_credits: 0)
    payload = resource(id: "cs_no_credit", payment_intent: "pi_no_credit", payment_status: Stripe::EventType::PAID)

    result = described_class.call(
      stripe_event(Stripe::EventType::CHECKOUT_SESSION_COMPLETED, payload),
      connection:,
    )

    notification = business.notifications.find_by!(stripe_payment_intent_id: "pi_no_credit")
    expect(result).to be_accepted
    expect(notification).to have_attributes(
      status: "waiting_for_credit",
      failure_reason: Notifications::DemoCredit::INSUFFICIENT_REASON,
      sms_enqueued_at: nil,
      sms_job_id: nil,
    )
    expect(SendSmsJob.jobs).to be_empty
  end

  it "allows separate notifications for different event types of the same payment" do
    completed = resource(id: "cs_same", payment_intent: "pi_same", payment_status: Stripe::EventType::PAID)
    failed = resource(id: "pi_same", payment_intent: "pi_same")

    described_class.call(stripe_event(Stripe::EventType::CHECKOUT_SESSION_COMPLETED, completed), connection:)
    described_class.call(stripe_event(Stripe::EventType::PAYMENT_INTENT_PAYMENT_FAILED, failed), connection:)

    expect(business.notifications.where(stripe_payment_intent_id: "pi_same").count).to eq(2)
  end

  it "reuses the payment phone when a refund event omits billing phone" do
    business.notifications.create!(
      stripe_event_id: "evt_original_payment",
      stripe_event_type: Stripe::EventType::CHECKOUT_SESSION_COMPLETED,
      stripe_resource_id: "cs_original_payment",
      stripe_payment_intent_id: "pi_refund_phone",
      customer_phone: "+905305551111",
      amount_cents: 1250,
      currency: "TRY",
      sender: "EVENT",
      message_body: "Ödeme: 12.50 TRY",
    )
    refund = resource(id: "ch_refund", payment_intent: "pi_refund_phone", phone: nil)

    result = described_class.call(
      stripe_event(Stripe::EventType::CHARGE_REFUNDED, refund),
      connection:,
    )

    expect(result).to be_accepted
    expect(business.notifications.find_by(stripe_event_type: Stripe::EventType::CHARGE_REFUNDED)).to have_attributes(
      customer_phone: "+905305551111",
    )
  end

  it "reads a phone from an expanded payment method" do
    payment_method = Struct.new(:billing_details).new(Struct.new(:phone).new("+905305552222"))
    failed = resource(id: "pi_phone", phone: nil).tap { |value| value.payment_method = payment_method }

    result = described_class.call(
      stripe_event(Stripe::EventType::PAYMENT_INTENT_PAYMENT_FAILED, failed),
      connection:,
    )

    expect(result).to be_accepted
    expect(business.notifications.find_by(stripe_event_type: Stripe::EventType::PAYMENT_INTENT_PAYMENT_FAILED)).to have_attributes(
      customer_phone: "+905305552222",
    )
  end
end
