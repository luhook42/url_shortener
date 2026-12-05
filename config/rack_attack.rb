# frozen_string_literal: true

# Rate limits. Loaded by app.rb, which adds the middleware (use Rack::Attack)
# right after Rack::Cors.

# Counts live in Redis so every Puma worker shares them. Tests use an
# in-memory store, reset before each test, so each test starts from zero.
Rack::Attack.cache.store =
  if ENV['RACK_ENV'] == 'test'
    ActiveSupport::Cache::MemoryStore.new
  else
    ActiveSupport::Cache::RedisCacheStore.new(redis: RedisPool.pool)
  end
Rack::Attack.throttled_response_retry_after_header = true

# Caddy sets X-Forwarded-For itself but passes a client's Forwarded header
# through untouched, and Rack would otherwise prefer Forwarded. Reading only
# X-Forwarded-For stops clients faking req.ip to dodge the limits.
Rack::Request.forwarded_priority = [:x_forwarded]

# Named checks for the throttles below. Rack::Attack builds one of these per
# request and passes it to every throttle, so the path is decoded once.
class Rack::Attack::Request < ::Rack::Request # rubocop:disable Style/ClassAndModuleChildren
  # The API itself, but not short codes that happen to start with "links".
  API_PATH = %r{\A/links(?:/|\z)}.freeze

  # Sinatra decodes the path before routing (/%6Cinks reaches the /links
  # routes), so the throttles decode it too or encoded paths dodge the limits.
  # .b keeps a bad encoding like /%ff from raising in the match.
  def decoded_path
    @decoded_path ||= Rack::Utils.unescape_path(path).b
  end

  def api?
    API_PATH.match?(decoded_path)
  end

  def health?
    decoded_path == '/health'
  end

  def sign_in?
    post? && decoded_path == '/session'
  end

  def redirect?
    get? && !api? && !health?
  end

  # Normalized like User#email, so case and spaces don't give fresh limits.
  # (Rack::Attack also does this by default; this keeps it true if that changes.)
  def sign_in_email
    params['email'].to_s.strip.downcase.presence
  end

  # Set when this browser has signed in to this account before, with its
  # current password (lib/known_device.rb). Only looks the user up when the
  # request carries a device cookie.
  def known_device_id
    return @known_device_id if defined?(@known_device_id)

    token = cookies[KnownDevice::COOKIE]
    @known_device_id = token && sign_in_email && KNOWN_DEVICES.device_id(token, sign_in_user)
  end

  # Middleware runs outside Sinatra's request cycle, so check a connection out
  # and return it explicitly rather than leave one leased to this thread.
  def sign_in_user
    ActiveRecord::Base.connection_pool.with_connection { User.find_by(email: sign_in_email) }
  end
end

# Per minute. Sign-in is the tightest because each guess costs a bcrypt check,
# and it's also limited per email so spreading guesses across IPs doesn't help.
Rack::Attack.throttle('api/ip',        limit: 60,  period: 60) { |req| req.ip if req.api? }
Rack::Attack.throttle('redirect/ip',   limit: 600, period: 60) { |req| req.ip if req.redirect? }
Rack::Attack.throttle('sign-in/ip',    limit: 10,  period: 60) { |req| req.ip if req.sign_in? }

# Known devices skip the per-email limit, which is what lets anyone else lock
# an account's owner out. Each known device gets its own limit instead, so a
# stolen device cookie still can't guess quickly.
Rack::Attack.throttle('sign-in/email', limit: 5, period: 60) do |req|
  req.sign_in_email if req.sign_in? && !req.known_device_id
end
Rack::Attack.throttle('sign-in/device', limit: 5, period: 60) { |req| req.known_device_id if req.sign_in? }

require_relative '../lib/security_log'

# One log line per blocked request, so Cloud Logging can count them. The path
# is cut to 200 characters: it's attacker-controlled, and a flood of huge
# paths shouldn't become a flood of huge log lines.
ActiveSupport::Notifications.subscribe('throttle.rack_attack') do |_name, _start, _finish, _id, payload|
  req = payload[:request]
  SecurityLog.event('rate_limited', ip: req.ip, rule: req.env['rack.attack.matched'], path: req.path[0, 200])
end
