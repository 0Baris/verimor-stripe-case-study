# frozen_string_literal: true

require "rails_helper"

RSpec.describe NotificationCreditRetry, type: :service do
  let!(:business) { Business.create!(name: "Credit Retry Biz", email: "credit-retry@example.com", password: "password123", demo_credits: 2) }

  def waiting_notification(business, index)
    business.notifications.create!(
      stripe_event_id: "evt_waiting_#{business.id}_#{index}",
      stripe_event_type: Stripe::EventType::CHECKOUT_SESSION_COMPLETED,
      stripe_resource_id: "cs_waiting_#{business.id}_#{index}",
      stripe_payment_intent_id: "pi_waiting_#{business.id}_#{index}",
      customer_phone: "+90530555#{format('%04d', index)}",
      amount_cents: 1250,
      currency: "TRY",
      sender: business.sms_sender_name,
      message_body: "Ödeme: 12.50 TRY",
      status: :waiting_for_credit,
      failure_reason: Notifications::DemoCredit::INSUFFICIENT_REASON,
    )
  end

  it "queues one waiting notification and does not queue it twice" do
    notification = waiting_notification(business, 1)

    result = described_class.call(notification:, business:)
    duplicate = described_class.call(notification:, business:)

    expect(result).to have_attributes(queued_count: 1, skipped_count: 0)
    expect(duplicate).to have_attributes(queued_count: 0, skipped_count: 1)
    expect(notification.reload).to have_attributes(status: "waiting_for_credit", failure_reason: nil)
    expect(notification.sms_enqueued_at).to be_present
    expect(notification.sms_job_id).to be_present
    expect(SendSmsJob.jobs.map { |job| job["args"] }).to eq([[ business.id, notification.id ]])
  end

  it "bulk queues only the current Business waiting notifications" do
    other_business = Business.create!(name: "Other Credit Retry Biz", email: "other-credit-retry@example.com", password: "password123")
    own = waiting_notification(business, 1)
    hidden = waiting_notification(other_business, 1)

    result = described_class.call_all(business:)

    expect(result).to have_attributes(queued_count: 1, skipped_count: 0)
    expect(own.reload).to be_waiting_for_credit
    expect(hidden.reload).to be_waiting_for_credit
    expect(SendSmsJob.jobs.map { |job| job["args"] }).to eq([[ business.id, own.id ]])
  end

  it "sends only as many queued notifications as available credits allow" do
    business.update!(demo_credits: 10)
    notifications = 11.times.map { |index| waiting_notification(business, index) }

    result = described_class.call_all(business:)
    queued_jobs = SendSmsJob.jobs.map { |job| job["args"] }
    queued_jobs.each { |args| SendSmsJob.new.perform(*args) }

    expect(result).to have_attributes(queued_count: 10, skipped_count: 0, remaining_count: 1)
    expect(business.reload.demo_credits).to eq(0)
    expect(notifications.count { |notification| notification.reload.sent? }).to eq(10)
    expect(notifications.count { |notification| notification.reload.waiting_for_credit? }).to eq(1)
  end

  it "does not retry permanent failures" do
    notification = business.notifications.create!(
      stripe_event_id: "evt_permanent",
      stripe_payment_intent_id: "pi_permanent",
      customer_phone: "+905305551111",
      amount_cents: 1250,
      currency: "TRY",
      sender: business.sms_sender_name,
      message_body: "Hata",
      status: :failed,
      failure_reason: "invalid sender",
    )

    result = described_class.call_all(business:)

    expect(result).to have_attributes(queued_count: 0, skipped_count: 0)
    expect(notification.reload).to be_failed
    expect(SendSmsJob.jobs).to be_empty
  end

  it "reconciles an unstarted pending notification when credits are empty" do
    business.update!(demo_credits: 0)
    notification = business.notifications.create!(
      stripe_event_id: "evt_stale_pending",
      stripe_event_type: Stripe::EventType::CHECKOUT_SESSION_COMPLETED,
      stripe_resource_id: "cs_stale_pending",
      stripe_payment_intent_id: "pi_stale_pending",
      customer_phone: "+905305551111",
      amount_cents: 1250,
      currency: "TRY",
      sender: business.sms_sender_name,
      message_body: "Ödeme: 12.50 TRY",
      status: :pending,
    )

    NotificationRepository.reconcile_unstarted_pending_for_credit!(business)

    expect(notification.reload).to have_attributes(
      status: "waiting_for_credit",
      failure_reason: Notifications::DemoCredit::INSUFFICIENT_REASON,
      sms_enqueued_at: nil,
      sms_job_id: nil,
    )
  end

  it "recovers a stale pending notification whose queued job disappeared" do
    notification = business.notifications.create!(
      stripe_event_id: "evt_orphaned_job",
      stripe_event_type: Stripe::EventType::CHECKOUT_SESSION_COMPLETED,
      stripe_resource_id: "cs_orphaned_job",
      stripe_payment_intent_id: "pi_orphaned_job",
      customer_phone: "+905305551111",
      amount_cents: 1250,
      currency: "TRY",
      sender: business.sms_sender_name,
      message_body: "Ödeme: 12.50 TRY",
      status: :pending,
      sms_enqueued_at: 10.minutes.ago,
      sms_job_id: "missing-sidekiq-job",
      updated_at: 10.minutes.ago,
    )

    NotificationRepository.reconcile_unstarted_pending_for_credit!(business)

    expect(notification.reload).to have_attributes(
      status: "waiting_for_credit",
      failure_reason: Notifications::ProcessingReason::SMS_JOB_ORPHANED,
      sms_enqueued_at: nil,
      sms_job_id: nil,
    )
  end

  it "recovers and requeues a stale job after its credit was already consumed" do
    business.update!(demo_credits: 0)
    notification = business.notifications.create!(
      stripe_event_id: "evt_orphaned_prepaid_job",
      stripe_event_type: Stripe::EventType::CHECKOUT_SESSION_COMPLETED,
      stripe_resource_id: "cs_orphaned_prepaid_job",
      stripe_payment_intent_id: "pi_orphaned_prepaid_job",
      customer_phone: "+905305551111",
      amount_cents: 1250,
      currency: "TRY",
      sender: business.sms_sender_name,
      message_body: "Ödeme: 12.50 TRY",
      status: :pending,
      attempts: 1,
      credit_consumed_at: 10.minutes.ago,
      sms_enqueued_at: 10.minutes.ago,
      sms_job_id: "missing-prepaid-job",
      updated_at: 10.minutes.ago,
    )

    NotificationRepository.reconcile_unstarted_pending_for_credit!(business)
    result = described_class.call(notification:, business:)

    expect(result.queued_count).to eq(1)
    expect(notification.reload).to have_attributes(
      status: "waiting_for_credit",
      credit_consumed_at: be_present,
      sms_job_id: be_present,
    )
    expect(business.reload.demo_credits).to eq(0)
  end
end
