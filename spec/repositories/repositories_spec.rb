require "rails_helper"

RSpec.describe "core repositories", type: :model do
  def build_notification(business, attributes = {})
    NotificationRepository.create!(
      business:,
      attributes: {
        stripe_event_id: "evt_#{SecureRandom.hex(4)}",
        stripe_event_type: Stripe::EventType::CHECKOUT_SESSION_COMPLETED,
        stripe_resource_id: "cs_#{SecureRandom.hex(4)}",
        stripe_payment_intent_id: "pi_#{SecureRandom.hex(4)}",
        customer_phone: "+905305551111",
        amount_cents: 2500,
        currency: "TRY",
        sender: "TEST",
        message_body: "Ödeme: 25.00 TRY",
      }.merge(attributes),
    )
  end

  describe BusinessRepository do
    it "performs CRUD and atomic credit operations" do
      business = described_class.create!(name: "Repository Business", email: "repo@example.com")

      expect(described_class.find(business.id)).to eq(business)
      expect(described_class.find_by_email("REPO@EXAMPLE.COM")).to eq(business)

      described_class.update!(business, name: "Updated Business")
      expect(business.reload.name).to eq("Updated Business")

      described_class.add_demo_credits!(business, 100)
      expect(business.reload.demo_credits).to eq(100)
      expect { described_class.add_demo_credits!(business, -1) }.to raise_error(ArgumentError)
      expect(described_class.reserve_demo_credit!(business)).to be(true)
      expect(described_class.reserve_demo_credit!(business)).to be(true)
      expect(business.reload.demo_credits).to eq(98)

      described_class.destroy!(business)
      expect(described_class.find_by_id(business.id)).to be_nil
    end
  end

  describe NotificationRepository do
    let!(:business) { BusinessRepository.create!(name: "Notification Business") }
    let!(:other_business) { BusinessRepository.create!(name: "Other Notification Business") }
    let!(:notification) { build_notification(business) }

    it "keeps reads and CRUD tenant-scoped" do
      other_notification = build_notification(other_business)

      expect(described_class.for_business(business)).to contain_exactly(notification)
      expect(described_class.find_for_business!(business, notification.id)).to eq(notification)
      expect { described_class.find_for_business!(business, other_notification.id) }
        .to raise_error(ActiveRecord::RecordNotFound)
      expect {
        described_class.update!(business:, notification: other_notification, attributes: { failure_reason: "leak" })
      }.to raise_error(ActiveRecord::RecordNotFound)

      forced_scope = described_class.create!(
        business:,
        attributes: {
          business_id: other_business.id,
          stripe_event_id: "evt_forced_scope",
          stripe_resource_id: "cs_forced_scope",
          stripe_payment_intent_id: "pi_forced_scope",
          customer_phone: "+905305551111",
          amount_cents: 2500,
          currency: "TRY",
          sender: "TEST",
          message_body: "Ödeme: 25.00 TRY",
        },
      )
      expect(forced_scope.business_id).to eq(business.id)

      described_class.update!(business:, notification:, attributes: { failure_reason: "temporary" })
      expect(notification.reload.failure_reason).to eq("temporary")

      expect(described_class.filter(
        described_class.ordered_for_business(business),
        phone: "530555",
      )).to contain_exactly(notification, forced_scope)
      expect(described_class.find_duplicate(
        business:,
        event_type: notification.stripe_event_type,
        resource_id: notification.stripe_resource_id,
        event_id: notification.stripe_event_id,
      )).to eq(notification)

      described_class.destroy!(business:, notification:)
      described_class.destroy!(business:, notification: forced_scope)
      expect(described_class.for_business(business)).to be_empty
    end
  end

  describe SmsTemplateRepository do
    let!(:business) { BusinessRepository.create!(name: "Template Business") }
    let!(:other_business) { BusinessRepository.create!(name: "Other Template Business") }

    it "finds, upserts and destroys only the business template" do
      template = described_class.find_by_event_type(
        business:,
        event_type: :payment_succeeded,
      )
      expect(template).to be_present

      described_class.upsert!(
        business:,
        event_type: :payment_succeeded,
        attributes: { body: "Yeni tutar: {tutar}", active: false },
      )
      expect(template.reload).to have_attributes(body: "Yeni tutar: {tutar}", active: false)
      expect {
        described_class.update!(
          business: other_business,
          template:,
          attributes: { active: true },
        )
      }.to raise_error(ActiveRecord::RecordNotFound)

      described_class.destroy!(business:, template:)
      expect(described_class.find_by_event_type(business:, event_type: :payment_succeeded)).to be_nil
    end
  end

  describe StripeConnectionRepository do
    let!(:business) { BusinessRepository.create!(name: "Connection Business") }

    it "resolves active connections by business, account and webhook id" do
      connection = described_class.create!(
        business:,
        attributes: { stripe_account_id: "acct_repo", scope: "restricted_api_key" },
      )

      expect(described_class.for_business(business)).to eq(connection)
      expect(described_class.active_for_business(business)).to eq(connection)
      expect(described_class.find_by_account_id("acct_repo", active: true)).to eq(connection)
      expect(described_class.find_by_webhook_public_id(connection.webhook_public_id)).to eq(connection)

      other_business = BusinessRepository.create!(name: "Other Connection Business")
      expect {
        described_class.update!(
          business: other_business,
          connection:,
          attributes: { scope: "leak" },
        )
      }.to raise_error(ActiveRecord::RecordNotFound)

      described_class.update!(business:, connection:, attributes: { uninstalled_at: Time.current })
      expect(described_class.active_for_business(business)).to be_nil
      expect(described_class.find_by_account_id("acct_repo", active: true)).to be_nil

      described_class.destroy!(business:, connection:)
      expect(described_class.for_business(business)).to be_nil
    end
  end

  describe StripeWebhookDeliveryRepository do
    let!(:business) { BusinessRepository.create!(name: "Delivery Business") }
    let!(:other_business) { BusinessRepository.create!(name: "Other Delivery Business") }
    let!(:connection) do
      StripeConnectionRepository.create!(
        business:,
        attributes: { stripe_account_id: "acct_delivery" },
      )
    end
    let!(:other_connection) do
      StripeConnectionRepository.create!(
        business: other_business,
        attributes: { stripe_account_id: "acct_other_delivery" },
      )
    end

    it "scopes delivery CRUD through the connection account" do
      delivery = described_class.create!(
        connection:,
        attributes: { raw_payload: "{}", stripe_event_id: "evt_delivery" },
      )
      other_delivery = described_class.create!(
        connection: other_connection,
        attributes: { raw_payload: "{}", stripe_event_id: "evt_other_delivery" },
      )

      expect(described_class.for_business(business)).to contain_exactly(delivery)
      expect(described_class.find_for_connection!(connection, delivery.id)).to eq(delivery)
      expect { described_class.find_for_connection!(connection, other_delivery.id) }
        .to raise_error(ActiveRecord::RecordNotFound)
      expect(described_class.find_for_event(connection, "evt_delivery")).to eq(delivery)
      expect {
        described_class.update!(
          connection: other_connection,
          delivery:,
          attributes: { status: :failed },
        )
      }.to raise_error(ActiveRecord::RecordNotFound)

      described_class.update!(connection:, delivery:, attributes: { status: :processed })
      expect(delivery.reload).to be_processed

      described_class.destroy!(connection:, delivery:)
      expect(described_class.for_connection(connection)).to be_empty
    end

    it "does not expose an earlier Business delivery when an account id is reassigned" do
      old_delivery = described_class.create!(
        connection:,
        attributes: { raw_payload: "{}", stripe_event_id: "evt_old_tenant" },
      )
      StripeConnectionRepository.update!(
        business:,
        connection:,
        attributes: { stripe_account_id: "acct_delivery_replaced" },
      )
      reassigned_business = BusinessRepository.create!(name: "Reassigned Account Business")
      reassigned_connection = StripeConnectionRepository.create!(
        business: reassigned_business,
        attributes: { stripe_account_id: "acct_delivery" },
      )

      expect(described_class.for_connection(reassigned_connection)).not_to include(old_delivery)
      expect(described_class.for_business(business)).to include(old_delivery)
    end
  end

  describe StripeAppLinkCodeRepository do
    let!(:business) { BusinessRepository.create!(name: "Link Code Business") }

    it "issues, locks, consumes and destroys one-time codes" do
      raw_code, record = described_class.issue_for(business)

      expect(described_class.usable_for_business(business)).to include(record)
      expect(described_class.lock_by_digest(StripeAppLinkCode.digest(raw_code))).to eq(record)
      other_business = BusinessRepository.create!(name: "Other Link Code Business")
      expect {
        described_class.mark_used!(business: other_business, link: record)
      }.to raise_error(ActiveRecord::RecordNotFound)

      described_class.mark_used!(business:, link: record)
      expect(described_class.usable_for_business(business)).to be_empty

      described_class.destroy!(business:, link: record)
      expect { described_class.find_for_business!(business, record.id) }
        .to raise_error(ActiveRecord::RecordNotFound)
    end

    it "retries a code collision and invalidates the previous active code" do
      old_code, old_record = described_class.issue_for(business)
      collision_number = old_code.to_i
      replacement_number = (collision_number + 1) % (10**Stripe::LinkCode::LENGTH)
      allow(SecureRandom).to receive(:random_number)
        .and_return(collision_number, replacement_number)

      new_code, new_record = described_class.issue_for(business)

      expect(new_code).to eq(format("%0#{Stripe::LinkCode::LENGTH}d", replacement_number))
      expect(new_record).to be_usable
      expect(old_record.reload.used_at).to be_present
    end
  end
end
