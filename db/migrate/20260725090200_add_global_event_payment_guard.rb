class AddGlobalEventPaymentGuard < ActiveRecord::Migration[8.1]
  def up
    add_index :notifications,
      %i[stripe_payment_intent_id stripe_event_type],
      unique: true,
      name: "index_notifications_on_payment_and_event_type"
  end

  def down
    remove_index :notifications, name: "index_notifications_on_payment_and_event_type"
  end
end
