class PlatformizeStripeConnections < ActiveRecord::Migration[8.1]
  def change
    remove_column :stripe_connections, :access_token, :text
    remove_column :stripe_connections, :refresh_token, :text
    remove_column :businesses, :stripe_connection_type, :integer

    create_table :stripe_app_link_codes do |t|
      t.references :business, null: false, foreign_key: true
      t.string :token_digest, null: false
      t.datetime :expires_at, null: false
      t.datetime :used_at
      t.timestamps
    end

    add_index :stripe_app_link_codes, :token_digest, unique: true
    add_index :stripe_app_link_codes, %i[business_id used_at]
  end
end
