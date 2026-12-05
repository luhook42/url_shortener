# frozen_string_literal: true

require 'json'
require 'time'

# One JSON line per security event (failed sign-ins, rate limits, rejected
# tokens) so Cloud Logging can count them and alert on spikes. Never pass
# passwords, tokens, cookies or typed emails: people sometimes type a password
# into the email box, and these logs are copied off the VM.
module SecurityLog
  $stdout.sync = true # write each line now, not when Ruby's buffer fills up

  def self.event(name, **fields)
    fields = fields.transform_values { |value| value.is_a?(String) ? utf8(value) : value }
    $stdout.puts({ event: name, time: Time.now.utc.iso8601(3), **fields }.to_json)
  end

  # Paths are attacker-controlled and can hold any bytes, and to_json raises
  # on invalid UTF-8. Bad bytes become U+FFFD instead of a 500.
  def self.utf8(value)
    value.dup.force_encoding(Encoding::UTF_8).scrub
  end
end
