# frozen_string_literal: true

require_relative 'test_helper'

# Redis can hold a URL that never went through the API's checks (a
# hand-edited cache key). Redirects must still refuse it. Postgres can't hold
# one any more: see the check constraints in DbConstraintsTest.
class StoredUrlValidationTest < AppTestCase
  def test_bad_url_in_cache_is_never_redirected_to
    RedisPool.safely { |redis| redis.set('link:abc1234', 'javascript:alert(1)') }

    get '/abc1234'

    assert_equal 404, last_response.status
    assert_nil last_response.headers['Location']
  end
end
