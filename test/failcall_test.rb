# frozen_string_literal: true

require_relative 'test_helper'

class FailcallTest < Minitest::Test
  FAILCALL = TestSupport.load_mutator('failcall')
  HEAD = "a = x = i = b = nil\n"

  def mutants(src, mode)
    TestSupport.sample_mutants(FAILCALL, HEAD + src, mode, seeds: 40).map { |m| m&.delete_prefix(HEAD) }.uniq
  end

  def wrap(wrong, right) = "(begin; #{wrong}; puts \"emi: no error\"; rescue StandardError, NotImplementedError; end; #{right})"

  {
    ['x.m(a)', 'more'] => ['x.m(a, 9, 9, 9, 9)', 'x.m(a, nil, nil, nil, nil)'],
    ['x[i]', 'more'] => ['x[i, 9, 9, 9, 9]', 'x[i, nil, nil, nil, nil]'],
    ['x.m', 'splat'] => ['x.m(*[9, 9, 9, 9])'],
    ['x.m a', 'keyword'] => ['x.m(a, emi_k: 1)'],
    ['x.m(a) { |v| v }', 'keyword'] => ['x.m(a, emi_k: 1) { |v| v }'],
    ['x.m(a, 1)', 'fewer'] => ['x.m(a)'],
    ['x.m(a, 1)', 'type'] => ['x.m(:emi, 1)', 'x.m(Object.new, 1)', 'x.m(nil, 1)'],
    ['a + b', 'type'] => ['a + :emi', 'a + Object.new', 'a + nil'],
    ['x.push(a)', 'frozen'] => ['x.dup.freeze.push(a)'],
    ['x.sort!', 'frozen'] => ['x.dup.freeze.sort!()']
  }.each do |(src, mode), wrong|
    define_method(:"test_#{mode}_#{src.inspect}") { assert_equal wrong.map { |w| wrap(w, src) }.sort, mutants(src, mode).sort }
  end

  def test_other_calls_are_left_alone
    ['foo(1)', 'self.m(1)', 'K.m(1)', 'x.m = 1', 'x[0] = 1', 'x&.m', 'x.m(*a)', 'x.m(k: 1)',
     'x.m(&b)', 'x.m { break 1 }', 'x == a', 'x.send(:m)', "x.m(<<~T)\n  hi\nT\n"].each do |src|
      assert_equal [nil], mutants(src, 'mix'), src
    end
  end

  def test_only_the_inner_call_can_fail
    args = ['9, 9, 9, 9', 'nil, nil, nil, nil', '*[9, 9, 9, 9]', 'emi_k: 1']
    receivers = args.map { |a| "#{wrap("x.m(#{a})", 'x.m')}.n" }
    arguments = args.map { |a| "x.m(#{wrap("a.n(#{a})", 'a.n')})" }
    assert_equal receivers.sort, mutants('x.m.n', 'mix').sort
    assert_equal arguments.sort, mutants('x.m(a.n)', 'mix').sort
  end

  def test_calls_that_take_anything_are_not_given_more
    assert_equal [nil], mutants('x.push(a)', 'more')
    assert_equal [nil], mutants('x.include?(a)', 'type')
  end
end
