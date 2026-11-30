# frozen_string_literal: true

require_relative 'test_helper'

# Signed-in users only see and change their own links. The API token (scripts)
# still manages every link.
class OwnershipTest < AppTestCase
  PASSWORD = 'correct horse battery staple'

  def setup
    super
    header 'Authorization', nil
    @alice = User.create!(email: 'alice@example.com', password: PASSWORD)
    @bob = User.create!(email: 'bob@example.com', password: PASSWORD)
    @alices_link = Link.create!(short_code: 'alice01', long_url: 'https://alice.example', user: @alice)
  end

  def test_cannot_edit_someone_elses_link
    sign_in_as 'bob@example.com'
    put '/links/alice01', url: 'https://evil.example'

    assert_equal 404, last_response.status
    assert_equal 'https://alice.example', @alices_link.reload.long_url
  end

  def test_owner_can_edit_their_link
    sign_in_as 'alice@example.com'
    put '/links/alice01', url: 'https://alice.example/new'

    assert_equal 200, last_response.status
  end

  def test_list_shows_only_your_own_links
    sign_in_as 'bob@example.com'
    get '/links'

    assert_equal [], JSON.parse(last_response.body)
  end

  def test_new_links_belong_to_whoever_created_them
    sign_in_as 'bob@example.com'
    post '/links', url: 'https://bob.example'

    assert_equal @bob, Link.find_by(long_url: 'https://bob.example').user
  end

  def test_api_token_still_manages_every_link
    header 'Authorization', 'Bearer test-token'
    put '/links/alice01', url: 'https://alice.example/by-script'

    assert_equal 200, last_response.status
  end

  private

  def sign_in_as(email)
    post '/session', email: email, password: PASSWORD
    assert_equal 200, last_response.status
  end
end
