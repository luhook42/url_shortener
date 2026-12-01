# frozen_string_literal: true

require_relative 'test_helper'

# Visitors who never sign in (health checks, people clicking short links)
# must not be handed a session cookie they never asked for.
class SessionCookieTest < AppTestCase
  def setup
    super
    header 'Authorization', nil
  end

  def test_health_sets_no_cookie
    get '/health'

    assert_equal 200, last_response.status
    assert_nil last_response.headers['set-cookie']
  end

  def test_redirect_sets_no_cookie
    Link.create!(short_code: 'abc1234', long_url: 'https://example.com')
    get '/abc1234'

    assert_equal 302, last_response.status
    assert_nil last_response.headers['set-cookie']
  end
end
