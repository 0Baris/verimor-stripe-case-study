class AddApiKeyToStripeConnections < ActiveRecord::Migration[8.1]
  def change
    add_column :stripe_connections, :api_key, :text
  end
end
