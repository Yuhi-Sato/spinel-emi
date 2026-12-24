# frozen_string_literal: true

require_relative 'test_helper'
require_relative '../tools/cause'

# tools/cause.rb: the causes upstream asked to hold back.
class CauseTest < Minitest::Test
  include TestSupport

  def causes(source, output = '') = EMI::Cause.of(source, output).keys

  def test_a_block_on_a_call_that_does_not_run_it
    assert_equal [1], causes('p "a".strip { |*| break 9 }')
    assert_equal [1], causes('p [].length { }')
    assert_equal [1], causes('p [].length { |b| b }')
    assert_empty causes('p [1].map { |v| v }')
    assert_empty causes("def y(v) = yield(v)\np y(1) { |v| v }")
  end

  def test_send_of_a_name_known_at_run_time
    assert_equal [2], causes('p [1].send([:first, :itself][ARGV.size])')
    assert_empty causes('p [1].send(:first)')
  end

  def test_a_method_object
    assert_equal [3], causes('p [1].method(:first).call')
  end

  def test_a_declaration_that_may_not_run_or_comes_later
    assert_equal [4], causes("class A\n  include Comparable if ARGV.empty?\nend")
    assert_equal [4], causes("class A\n  begin\n    def f = 1\n  end\nend\np A.new.f")
    assert_equal [4], causes("class A; end\nputs A.new\nclass A\n  def to_s = \"late\"\nend")
    assert_equal [4], causes("p \"a\".respond_to?(:shout)\ndef shout = 1")
    assert_empty causes("class A\n  include Comparable\n  def f = 1\n  private :f\nend\np A.new")
  end

  def test_a_class_held_in_a_value
    assert_equal [5], causes("k = Struct\np k")
    assert_equal [5], causes("class A; end\np [A, 1][0].new")
    assert_empty causes("class A; end\nS = Struct.new(:a)\nC = Class.new(A)\np 1.is_a?(Integer), S.new(1)")
  end

  def test_an_element_type_that_has_to_widen_is_seen_in_what_spinel_printed
    error = 'cannot store String into an Array[Integer]: a typed array holds one kind of element (TypeError)'
    assert_equal [6], causes("a = [1]\na << \"s\"\np a", error)
    assert_empty causes("a = [1]\na << \"s\"\np a", 'undefined method for nil')
  end

  def test_command
    FileUtils.mkdir_p(dir = File.join(@tmp = Dir.mktmpdir('emi-test'), 'wrong', 'seed-0'))
    File.write(File.join(dir, 'min.rb'), "p 1.method(:+).call(2)\n")
    File.write(plain = File.join(@tmp, 'plain.rb'), "p 1 + 2\n")
    so, _, st = spinel_emi('cause', dir, plain)
    assert st.success?
    assert_equal "hold\t3\t#{dir}\tmethod: 1.method(:+)\nfile\t\t#{plain}\n", so
    _, _, st = spinel_emi('cause')
    refute st.success?
  ensure
    FileUtils.rm_rf(@tmp)
  end
end
