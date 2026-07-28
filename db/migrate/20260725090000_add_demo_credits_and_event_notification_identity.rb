class AddDemoCreditsAndEventNotificationIdentity < ActiveRecord::Migration[8.1]
  def up
    add_column :businesses, :demo_credits, :integer, default: 0, null: false
    add_column :notifications, :stripe_event_type, :string
    add_column :notifications, :stripe_resource_id, :string
    add_column :notifications, :credit_consumed_at, :datetime

    execute <<~SQL.squish
      UPDATE notifications
      SET stripe_event_type = 'checkout.session.completed',
          stripe_resource_id = stripe_payment_intent_id
      WHERE stripe_event_type IS NULL OR stripe_resource_id IS NULL
    SQL

    remove_index :notifications, :stripe_payment_intent_id
    add_index :notifications,
      %i[business_id stripe_event_type stripe_resource_id],
      unique: true,
      name: "index_notifications_on_business_event_resource"
    change_column_null :notifications, :stripe_event_type, false
    change_column_null :notifications, :stripe_resource_id, false
  end

  def down
    remove_index :notifications, name: "index_notifications_on_business_event_resource"
    add_index :notifications, :stripe_payment_intent_id, unique: true
    remove_column :notifications, :stripe_event_type
    remove_column :notifications, :stripe_resource_id
    remove_column :notifications, :credit_consumed_at
    remove_column :businesses, :demo_credits
  end
end
