# frozen_string_literal: true

require_relative 'test_helper'

# Short codes must be unpredictable: a code is effectively the password to a link.
class CodeGenerationTest < Minitest::Test
  def test_codes_match_the_redirect_format
    100.times { assert_match CODE_FORMAT, generate_code }
  end

  def test_codes_do_not_depend_on_rubys_default_seed
    previous = srand(1234)
    first = generate_code
    srand(1234)
    second = generate_code

    refute_equal first, second, 'codes must come from SecureRandom, not the seedable default generator'
  ensure
    srand(previous)
  end
end
