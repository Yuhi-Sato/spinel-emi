# frozen_string_literal: true

require_relative 'test_helper'
require_relative '../tools/group'

# tools/group.rb: bugs are merged by the rare marks they share.
class GroupTest < Minitest::Test
  def bug(error: [], cure: [], code: [], shape: [])
    { 'marks' => { 'error' => error, 'cure' => cure, 'code' => code, 'shape' => shape } }
  end

  def setup
    @bugs = [bug(error: %w[raise a], cure: %w[block]), bug(error: %w[raise b], cure: %w[send]),
             bug(error: %w[raise a], cure: %w[block]), bug(error: %w[raise c])]
  end

  def test_merges_what_is_alike_and_leaves_the_rest
    assert_equal [[0, 2], [1], [3]], EMI::Group.new(@bugs).groups(0.5).map(&:sort).sort
  end

  def test_one_group_at_zero_and_all_apart_above_one
    assert_equal 1, EMI::Group.new(@bugs).groups(0).size
    assert_equal 4, EMI::Group.new(@bugs).groups(1.1).size
  end

  def test_says_what_a_group_shares
    assert_includes EMI::Group.new(@bugs).reasons([0, 2]), 'cure: block (2/2)'
  end

  def test_a_common_mark_counts_less_than_a_rare_one
    group = EMI::Group.new(@bugs)
    assert_operator group.likeness(0, 1), :<, 0.2
    assert_in_delta 1.0, group.likeness(0, 2)
  end
end
