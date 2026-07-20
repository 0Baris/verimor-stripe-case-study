class StripeConnection < ApplicationRecord
  belongs_to :business

  encrypts :access_token, :refresh_token

  validates :stripe_account_id, presence: true, uniqueness: true
  validates :access_token, presence: true
end
