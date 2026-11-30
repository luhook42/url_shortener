# frozen_string_literal: true

# Links made by a signed-in user belong to them. Nullable: links from before
# accounts existed, or created by scripts with the API token, have no owner
# and can only be managed with the token.
class AddUserToLinks < ActiveRecord::Migration[8.1]
  def change
    add_reference :links, :user, foreign_key: true, null: true
  end
end
