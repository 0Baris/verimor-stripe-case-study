class RemoveStripeAccountIdFromBusinesses < ActiveRecord::Migration[8.1]
  def change
    remove_index :businesses, :stripe_account_id
    remove_column :businesses, :stripe_account_id, :string
  end
end
