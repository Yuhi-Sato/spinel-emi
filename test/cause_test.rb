# frozen_string_literal: true

require_relative 'test_helper'
require_relative '../tools/cause'

# tools/cause.rb: the forms upstream knows are not supported.
class CauseTest < Minitest::Test
  include TestSupport

  def causes(source) = EMI::Cause.of(source).keys

  def test_send_of_a_run_time_name_on_math_or_file
    assert_equal [1], causes('p Math.send([:sin, :cos][ARGV.size], 0)')
    assert_empty causes('p Math.send(:sin, 0)')
    assert_empty causes('p [1].send([:first, :last][ARGV.size])')
  end

  def test_parameters_of_a_method_object
    assert_equal [2], causes('p [1].method(:push).parameters')
    assert_equal [2], causes('p Kernel.method(:format).call("%d", 1)')
    assert_empty causes('p [1].method(:first).call')
  end

  def test_undef_method_in_a_block
    assert_equal [3], causes("class A; def f = 1; end\n[1].each { A.undef_method(:f) }")
    assert_empty causes("class A; undef_method :to_s; end")
  end

  def test_define_method_on_a_value_and_alias_method_of_a_run_time_name
    assert_equal [4], causes("k = [String, 1][0]\nk.define_method(:f) { 1 }")
    assert_equal [4], causes("class A; alias_method :f, [:to_s, :hash][0]; end")
    assert_empty causes("class A; define_method(:f) { 1 }; alias_method :g, :f; end")
  end

  def test_a_declaration_only_the_run_decides
    assert_equal [5], causes("class A\n  include Comparable if ARGV.empty?\nend")
    assert_equal [5], causes("class A\n  if ARGV.empty?\n    def to_s = 'a'\n  end\nend")
    assert_empty causes("class A\n  include Comparable\n  def f = 1\nend\nB = Class.new { def g = 1 }")
  end

  def test_what_spinel_said
    assert EMI::Cause.refused?('spinel: Class#define_method is not supported on a value (NotImplementedError)')
    assert EMI::Cause.refused?('spinel: a.rb:2: include of Comparable is not supported')
    refute EMI::Cause.refused?("spinel: a.rb:2: warning: x\na.rb:3: error: y\nspinel: C compilation failed")
    refute EMI::Cause.refused?("undefined method 'f' for nil (NoMethodError)")
  end

  def test_only_a_refusal_is_held_back
    FileUtils.mkdir_p(dir = File.join(@tmp = Dir.mktmpdir('emi-test'), 'wrong', 'seed-0'))
    File.write(File.join(dir, 'min.rb'), "p [1].method(:push).parameters\n")
    File.write(File.join(dir, 'got.txt'), "[]\n")
    so, _, st = spinel_emi('cause', dir)
    assert st.success?
    assert_equal "file\t2\t#{dir}\tparameters: [1].method(:push).parameters\n", so
    File.write(File.join(dir, 'err.txt'), 'parameters is not supported (NotImplementedError)')
    so, = spinel_emi('cause', dir)
    assert_equal "hold\t2\t#{dir}\tparameters: [1].method(:push).parameters\n", so
    _, _, st = spinel_emi('cause')
    refute st.success?
  ensure
    FileUtils.rm_rf(@tmp)
  end
end
