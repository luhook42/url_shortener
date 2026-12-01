# frozen_string_literal: true

# A backstop for writes that skip the app (psql, the console, rake tasks).
# Keep these in step with valid_http_url?, MAX_URL_LENGTH and CODE_FORMAT in
# app.rb, and with normalizes :email in models/user.rb.
class AddCheckConstraints < ActiveRecord::Migration[8.1]
  def change
    # ~* is case-insensitive: URI.parse (and so the app) accepts HTTPS://.
    add_check_constraint :links, "long_url ~* '^https?://'", name: 'links_long_url_http'
    add_check_constraint :links, 'length(long_url) <= 8000', name: 'links_long_url_length'
    add_check_constraint :links, "short_code ~ '^[a-zA-Z0-9]{7}$'", name: 'links_short_code_format'
    # The unique index treats Bob@x.com and bob@x.com as different emails.
    add_check_constraint :users, 'email = lower(email)', name: 'users_email_lowercase'
  end
end
