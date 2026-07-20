class AddBusinessToOauthApplications < ActiveRecord::Migration[8.1]
  def change
    add_reference :oauth_applications, :business, null: false, foreign_key: true, index: { unique: true }
  end
end
