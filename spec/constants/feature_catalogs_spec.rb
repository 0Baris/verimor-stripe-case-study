require "rails_helper"

RSpec.describe "feature-scoped constant catalogs" do
  it "keeps authentication and rate-limit policies stable" do
    expect(Auth::Password::MIN_LENGTH).to eq(8)
    expect(Auth::Password.valid?("Password123!")).to be(true)
    expect(Auth::Password.valid?("şifre123!")).to be(false)
    expect(Auth::Password.valid?("Şifre１２３!")).to be(true)
    expect(Auth::Password.valid?("Password123")).to be(false)
    expect(Auth::Errors.email_already_registered.message).to eq("Bu email ile kayıtlı bir hesap zaten var.")
    expect(RateLimit::Policy::PUBLIC_CALLBACK).to eq(limit: 60, period: 1.minute)
    expect(RateLimit::Policy::REGISTRATION).to eq(limit: 5, period: 1.minute)
    expect(RateLimit::Policy::SESSION_LOGIN).to eq(limit: 10, period: 1.minute)
    expect(RateLimit::Policy::BUSINESS).to eq(limit: 60, period: 1.minute)
    expect(RateLimit::Policy::STRIPE_UI).to eq(limit: 10, period: 1.minute)
  end

  it "maps supported Stripe events to their SMS templates" do
    expect(Stripe::WebhookEvent::TEMPLATE_EVENT_TYPES).to eq(
      {
        "checkout.session.completed" => :payment_succeeded,
        "checkout.session.expired" => :checkout_expired,
        "payment_intent.payment_failed" => :payment_failed,
        "charge.refunded" => :payment_refunded,
      },
    )
  end

  it "keeps SMS template defaults and placeholder contract" do
    expect(Sms::Template::AMOUNT_PLACEHOLDER).to eq("{tutar}")
    expect(Sms::Template::DEFAULT_BODIES.keys).to contain_exactly(
      :payment_succeeded, :checkout_expired, :payment_failed, :payment_refunded
    )
    expect(Sms::Template::DEFAULT_BODIES.values).to all include("{tutar}")
  end

  it "keeps notification and provider status values stable" do
    expect(Notifications::Status::PENDING).to eq(0)
    expect(Notifications::Status::SENT).to eq(1)
    expect(Notifications::Status::FAILED).to eq(2)
    expect(Notifications::WebhookDeliveryStatus::ALL.keys).to contain_exactly(
      :received, :verified, :processed, :ignored, :duplicate, :rejected, :failed
    )
    expect(Notifications::DemoCredit::DEFAULT_AMOUNT).to eq(100)
    expect(Sms::Provider::RETRY_COUNT).to eq(5)
    expect(Sms::Provider::DEFAULT_TIMEOUT_SECONDS).to eq(5)
    expect(Stripe::Credential::MAX_WEBHOOK_PAYLOAD_BYTES).to eq(1.megabyte)
  end

  it "keeps portal copy in one feature catalog" do
    expect(Portal::Copy::STATUS_LABELS.fetch("pending")).to eq("Bekliyor")
    expect(Portal::Copy::WEBHOOK_STATUS_LABELS.fetch("processed")).to eq("İşlendi")
    expect(Portal::Copy::NOT_FOUND_TITLE).to eq("Kayıt bulunamadı")
  end
end
