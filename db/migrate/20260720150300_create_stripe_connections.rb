class CreateStripeConnections < ActiveRecord::Migration[8.1]
  def change
    create_table :stripe_connections do |t|
      t.references :business, null: false, foreign_key: true, index: { unique: true }
      t.string :stripe_account_id, null: false
      t.text :access_token, null: false
      t.text :refresh_token

      t.timestamps
    end

    add_index :stripe_connections, :stripe_account_id, unique: true
  end
end
