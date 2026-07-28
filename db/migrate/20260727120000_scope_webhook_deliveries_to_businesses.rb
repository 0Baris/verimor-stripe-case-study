class ScopeWebhookDeliveriesToBusinesses < ActiveRecord::Migration[8.1]
  def up
    add_reference :stripe_webhook_deliveries, :business, foreign_key: true

    execute <<~SQL.squish
      UPDATE stripe_webhook_deliveries AS deliveries
      SET business_id = connections.business_id
      FROM stripe_connections AS connections
      WHERE deliveries.business_id IS NULL
        AND deliveries.stripe_account_id = connections.stripe_account_id
    SQL

    add_index :stripe_webhook_deliveries,
      %i[business_id created_at],
      name: "index_webhook_deliveries_on_business_and_created_at"
  end

  def down
    remove_index :stripe_webhook_deliveries, name: "index_webhook_deliveries_on_business_and_created_at"
    remove_reference :stripe_webhook_deliveries, :business, foreign_key: true
  end
end
