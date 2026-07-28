# frozen_string_literal: true

require "rails_helper"

RSpec.describe CreditRetrySweepJob, type: :job do
  def waiting_notification(business, suffix, created_at: nil)
    attributes = {
      stripe_event_id: "evt_sweep_#{business.id}_#{suffix}",
      stripe_event_type: Stripe::EventType::CHECKOUT_SESSION_COMPLETED,
      stripe_resource_id: "cs_sweep_#{business.id}_#{suffix}",
      stripe_payment_intent_id: "pi_sweep_#{business.id}_#{suffix}",
      customer_phone: "+905305551111",
      amount_cents: 1250,
      currency: "TRY",
      sender: business.sms_sender_name,
      message_body: "Ödeme: 12.50 TRY",
      status: :waiting_for_credit,
      failure_reason: Notifications::DemoCredit::INSUFFICIENT_REASON,
    }
    attributes[:created_at] = created_at if created_at
    business.notifications.create!(attributes)
  end

  before do
    allow(described_class).to receive(:ensure_scheduled)
  end

  it "sweeps only businesses with automatic sending enabled" do
    enabled = Business.create!(name: "Auto Sweep", email: "auto-sweep@example.com", password: "password123", demo_credits: 2, auto_send_credit_waiting_sms: true)
    disabled = Business.create!(name: "Manual Sweep", email: "manual-sweep@example.com", password: "password123", demo_credits: 2)
    enabled_notification = waiting_notification(enabled, "enabled")
    disabled_notification = waiting_notification(disabled, "disabled")

    described_class.new.perform

    expect(enabled_notification.reload).to have_attributes(status: "waiting_for_credit", sms_enqueued_at: be_present)
    expect(disabled_notification.reload).to have_attributes(status: "waiting_for_credit", sms_enqueued_at: nil)
  end

  it "reconciles orphaned jobs in the background even when automatic sending is disabled" do
    business = Business.create!(
      name: "Manual Orphan",
      email: "manual-orphan@example.com",
      password: "password123",
      demo_credits: 0,
      auto_send_credit_waiting_sms: false,
    )
    notification = waiting_notification(business, "orphan")
    notification.update_columns(
      sms_enqueued_at: 10.minutes.ago,
      sms_job_id: "missing-job",
      updated_at: 10.minutes.ago,
    )

    described_class.new.perform

    expect(notification.reload).to have_attributes(
      status: "waiting_for_credit",
      sms_enqueued_at: nil,
      sms_job_id: nil,
      failure_reason: Notifications::ProcessingReason::SMS_JOB_ORPHANED,
    )
  end

  it "does not sweep notifications older than the Business age limit" do
    business = Business.create!(
      name: "Expired Sweep",
      email: "expired-sweep@example.com",
      password: "password123",
      demo_credits: 2,
      auto_send_credit_waiting_sms: true,
      credit_waiting_max_age_seconds: 1.hour.to_i,
    )
    notification = waiting_notification(business, "expired", created_at: 2.hours.ago)

    described_class.new.perform

    expect(notification.reload.sms_enqueued_at).to be_nil
    expect(notification).to be_waiting_for_credit
  end

  it "spaces batches by the configured delay" do
    business = Business.create!(
      name: "Batch Sweep",
      email: "batch-sweep@example.com",
      password: "password123",
      demo_credits: 51,
      auto_send_credit_waiting_sms: true,
    )
    51.times { |index| waiting_notification(business, index) }

    described_class.new.perform

    jobs = SendSmsJob.jobs.sort_by { |job| job["at"].to_f }
    expect(jobs.size).to eq(51)
    expect(jobs.first["at"]).to be_nil
    expect(jobs[50]["at"]).to be_within(2).of(Time.now.to_f + Sms::Provider::BATCH_DELAY_SECONDS)
  end

  it "does not delete a sweep lock acquired by a newer owner" do
    Sidekiq.redis { |redis| redis.del(Sms::Provider::SWEEP_LOCK_KEY) }
    candidates = instance_double(ActiveRecord::Relation)
    allow(BusinessRepository).to receive(:auto_credit_retry_candidates).and_return(candidates)
    allow(candidates).to receive(:find_each) do
      Sidekiq.redis { |redis| redis.set(Sms::Provider::SWEEP_LOCK_KEY, "new-owner") }
    end

    described_class.new.perform

    expect(Sidekiq.redis { |redis| redis.get(Sms::Provider::SWEEP_LOCK_KEY) }).to eq("new-owner")
  ensure
    Sidekiq.redis { |redis| redis.del(Sms::Provider::SWEEP_LOCK_KEY) }
  end
end
