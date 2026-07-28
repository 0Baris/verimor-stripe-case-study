class AddPortalCredentialsToBusinesses < ActiveRecord::Migration[8.1]
  def up
    add_column :businesses, :email, :string
    add_column :businesses, :password_digest, :string

    Business.reset_column_information
    Business.find_each do |business|
      business.update_columns(
        email: "legacy-#{business.public_id}@invalid.local",
        password_digest: BCrypt::Password.create(SecureRandom.hex(32)),
      )
    end

    change_column_null :businesses, :email, false
    change_column_null :businesses, :password_digest, false
    add_index :businesses, "LOWER(email)", unique: true, name: "index_businesses_on_lower_email"
  end

  def down
    remove_index :businesses, name: "index_businesses_on_lower_email"
    remove_column :businesses, :password_digest
    remove_column :businesses, :email
  end
end
