class CreateApiCredentials < ActiveRecord::Migration[8.1]
  def change
    create_table :api_credentials do |t|
      t.references :business, null: false, foreign_key: true, index: { unique: true }
      t.string :client_id, null: false
      t.string :client_secret_digest, null: false

      t.timestamps
    end

    add_index :api_credentials, :client_id, unique: true
  end
end
