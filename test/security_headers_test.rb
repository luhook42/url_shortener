# frozen_string_literal: true

require_relative 'test_helper'

# Browser security headers the app sets on its own responses.
class SecurityHeadersTest < AppTestCase
  # Browsers removed the XSS auditor that "1; mode=block" turned on, and the
  # auditor itself could be abused to leak data, so the advice is "0".
  def test_xss_auditor_header_is_off
    get '/health'

    assert_equal '0', last_response.headers['x-xss-protection']
  end

  # Rack::Protection's XSSHeader sets both headers; switching the XSS one off
  # must not lose nosniff.
  def test_nosniff_is_still_set
    ['/health', '/nope123'].each do |path|
      get path

      assert_equal 'nosniff', last_response.headers['x-content-type-options'], path
    end
  end
end
