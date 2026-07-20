class EnforceNotificationPaymentIntentIdempotency < ActiveRecord::Migration[8.1]
  def change
    change_column_null :notifications, :stripe_payment_intent_id, false
    remove_index :notifications, :stripe_payment_intent_id
    add_index :notifications, :stripe_payment_intent_id, unique: true
  end
end
