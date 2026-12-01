# frozen_string_literal: true

require_relative 'test_helper'

# Postgres refuses rows the app would never write, so psql, the console or a
# rake task can't store them either.
class DbConstraintsTest < AppTestCase
  def test_non_http_url_is_refused
    assert_raises(ActiveRecord::CheckViolation) do
      Link.create!(short_code: 'abc1234', long_url: 'javascript:alert(1)')
    end
  end

  # URI schemes are case-insensitive, and valid_http_url? accepts this.
  def test_uppercase_scheme_is_allowed
    Link.create!(short_code: 'abc1234', long_url: 'HTTPS://example.com')
  end

  def test_overlong_url_is_refused
    assert_raises(ActiveRecord::CheckViolation) do
      Link.create!(short_code: 'abc1234', long_url: "https://example.com/#{'a' * 8000}")
    end
  end

  def test_code_outside_redirect_format_is_refused
    assert_raises(ActiveRecord::CheckViolation) do
      Link.create!(short_code: 'bad', long_url: 'https://example.com')
    end
  end

  # A SQL fragment skips normalizes, like a psql UPDATE would. (The hash form,
  # update_all(email: ...), still lowercases the value.)
  def test_mixed_case_email_is_refused
    user = User.create!(email: 'bob@example.com', password: 'correct horse battery staple')

    assert_raises(ActiveRecord::CheckViolation) do
      User.where(id: user.id).update_all(['email = ?', 'Bob@Example.com'])
    end
  end
end
