# frozen_string_literal: true

require_relative 'test_helper'

# A URL too long for a Location header could never redirect, and would waste
# space in Postgres and Redis.
class UrlLengthTest < AppTestCase
  def url_of_length(length)
    base = 'https://example.com/'
    base + ('a' * (length - base.length))
  end

  def test_longest_allowed_url_is_accepted
    post '/links', url: url_of_length(2048)

    assert_equal 201, last_response.status
  end

  def test_longer_url_is_rejected
    post '/links', url: url_of_length(2049)

    assert_equal 400, last_response.status
    assert_equal 0, Link.count
  end
end
