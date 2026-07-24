class CreateStripeWebhookDeliveries < ActiveRecord::Migration[8.1]
  def change
    create_table :stripe_webhook_deliveries do |t|
      t.text :raw_payload, null: false
      t.text :stripe_signature
      t.string :stripe_event_id
      t.string :event_type
      t.string :stripe_account_id
      t.string :status, null: false, default: "received"
      t.string :processing_error
      t.datetime :processed_at
      t.timestamps
    end

    add_index :stripe_webhook_deliveries, :stripe_event_id
    add_index :stripe_webhook_deliveries, [ :status, :created_at ]
  end
end
