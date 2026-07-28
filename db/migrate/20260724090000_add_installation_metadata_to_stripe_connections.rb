class AddInstallationMetadataToStripeConnections < ActiveRecord::Migration[8.1]
  def up
    add_column :stripe_connections, :scope, :string
    add_column :stripe_connections, :livemode, :boolean, null: false, default: false
    add_column :stripe_connections, :installed_at, :datetime
    add_column :stripe_connections, :uninstalled_at, :datetime

    execute <<~SQL.squish
      UPDATE stripe_connections
      SET installed_at = created_at
      WHERE installed_at IS NULL
    SQL

    change_column_null :stripe_connections, :installed_at, false
  end

  def down
    remove_column :stripe_connections, :uninstalled_at
    remove_column :stripe_connections, :installed_at
    remove_column :stripe_connections, :livemode
    remove_column :stripe_connections, :scope
  end
end
