# frozen_string_literal: true

require_relative 'test_helper'

# Security events are logged as one JSON line each, so Cloud Logging can count
# them. They name the account, never what someone typed.
class SecurityLogTest < AppTestCase
  PASSWORD = 'correct horse battery staple'

  def setup
    super
    header 'Authorization', nil
    @user = User.create!(email: 'owner@example.com', password: PASSWORD)
  end

  def events(out, name)
    out.lines.grep(/\A\{/).map { |line| JSON.parse(line) }.select { |e| e['event'] == name }
  end

  def test_failed_sign_in_logs_the_account_but_not_what_was_typed
    out, = capture_io { post '/session', email: 'owner@example.com', password: 'wrong-password-123' }

    assert_equal([@user.id], events(out, 'sign_in_failed').map { |e| e['user_id'] })
    refute_includes out, 'owner@example.com'
    refute_includes out, 'wrong-password-123'
  end

  def test_password_typed_into_the_email_box_is_not_logged
    out, = capture_io { post '/session', email: PASSWORD, password: 'x' }

    assert_equal([nil], events(out, 'sign_in_failed').map { |e| e['user_id'] })
    refute_includes out, PASSWORD
  end

  def test_successful_sign_in_is_logged
    out, = capture_io { post '/session', email: 'owner@example.com', password: PASSWORD }

    assert_equal([@user.id], events(out, 'sign_in_succeeded').map { |e| e['user_id'] })
  end

  def test_rejected_api_request_is_logged
    out, = capture_io { get '/links' }

    assert_equal(['/links'], events(out, 'api_unauthorized').map { |e| e['path'] })
  end

  # Puma passes raw bytes through, and to_json raises on invalid UTF-8. Logging
  # must never turn a 401 or 429 into a 500.
  def test_path_with_invalid_utf8_is_still_logged
    out, = capture_io { get '/links/x', {}, 'PATH_INFO' => "/links/\xFF".b }

    assert_equal 401, last_response.status
    assert_equal(['/links/�'], events(out, 'api_unauthorized').map { |e| e['path'] })
  end

  def test_rate_limit_still_applies_to_paths_with_invalid_utf8
    out, = capture_io { 61.times { get '/links/x', {}, 'PATH_INFO' => "/links/\xFF".b } }

    assert_equal 429, last_response.status
    assert_equal(['api/ip'], events(out, 'rate_limited').map { |e| e['rule'] })
  end

  def test_rate_limited_request_is_logged
    out, = capture_io { 11.times { |i| post '/session', email: "guess#{i}@example.com", password: 'x' } }

    assert_equal(['sign-in/ip'], events(out, 'rate_limited').map { |e| e['rule'] })
  end
end
