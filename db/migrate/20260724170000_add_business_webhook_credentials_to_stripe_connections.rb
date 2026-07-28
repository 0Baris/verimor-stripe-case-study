class AddBusinessWebhookCredentialsToStripeConnections < ActiveRecord::Migration[8.1]
  def up
    add_column :stripe_connections, :webhook_public_id, :string
    add_column :stripe_connections, :webhook_signing_secret, :text
    add_index :stripe_connections, :webhook_public_id, unique: true

    StripeConnection.reset_column_information
    StripeConnection.find_each do |connection|
      connection.update_columns(webhook_public_id: SecureRandom.hex(24))
    end

    change_column_null :stripe_connections, :webhook_public_id, false
  end

  def down
    remove_index :stripe_connections, :webhook_public_id
    remove_column :stripe_connections, :webhook_public_id
    remove_column :stripe_connections, :webhook_signing_secret
  end
end
