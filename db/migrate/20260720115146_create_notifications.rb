class CreateNotifications < ActiveRecord::Migration[8.1]
  def change
    create_table :notifications do |t|
      t.references :business, null: false, foreign_key: true
      t.string :stripe_event_id, null: false
      t.string :stripe_payment_intent_id
      t.string :customer_phone, null: false
      t.integer :amount_cents, null: false
      t.string :currency, default: "USD", null: false
      t.text :message_body, null: false
      t.integer :status, null: false, default: 0
      t.string :provider_message_id
      t.string :failure_reason
      t.integer :attempts, null: false, default: 0
      t.datetime :sent_at

      t.timestamps
    end

    add_index :notifications, [ :business_id, :stripe_event_id ], unique: true
    add_index :notifications, :stripe_payment_intent_id
  end
end
