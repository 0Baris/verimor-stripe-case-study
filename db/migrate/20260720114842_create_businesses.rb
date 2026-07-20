class CreateBusinesses < ActiveRecord::Migration[8.1]
  def change
    create_table :businesses do |t|
      t.string :name, null: false
      t.string :public_id, null: false
      t.integer :stripe_connection_type, null: false, default: 0
      t.string :stripe_account_id
      t.text :stripe_api_key_ciphertext
      t.string :sms_sender_name

      t.timestamps
    end

    add_index :businesses, :public_id, unique: true
    add_index :businesses, :stripe_account_id, unique: true
  end
end
