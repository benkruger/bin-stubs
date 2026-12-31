# frozen_string_literal: true

require 'test_helper'

class AddTest < ActiveSupport::TestCase
  test 'adds two numbers' do
    assert_equal 3, Add.call(1, 2)
  end
end
