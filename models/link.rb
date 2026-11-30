# frozen_string_literal: true

# A short code and the URL it redirects to. Owned by the user who made it, or
# by nobody if it was made with the API token or before accounts existed.
class Link < ActiveRecord::Base
  belongs_to :user, optional: true
end
