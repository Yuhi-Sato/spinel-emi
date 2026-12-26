# frozen_string_literal: true

require_relative 'test_helper'

# What failcall.rb writes for each shape of call.
class FailcallTest < Minitest::Test
  MUTATOR = Module.new
  load(File.join(TestSupport::ROOT, 'mutators', 'failcall.rb'), MUTATOR)
  FAILCALL = Object.new.extend(MUTATOR)
  EVERY_LINE = { coverage: Hash.new(1) }.freeze
  HEAD = "a = x = i = b = nil\n"

  # Every program it can write for `src` with one edit, over a few random seeds; the locals of HEAD are known.
  def mutants(src, mode)
    Array.new(40) do |i|
      FAILCALL.send(:mutate, HEAD + src, Random.new(i), EVERY_LINE, { mode: mode, edits: 1 })&.first&.delete_prefix(HEAD)
    end.uniq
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
    ['foo(1)', 'self.m(1)', 'K.m(1)', 'x.m.n', 'x.m(a.n)', 'x.m = 1', 'x[0] = 1', 'x&.m', 'x.m(*a)', 'x.m(k: 1)',
     'x.m(&b)', 'x.m { break 1 }', 'x == a', 'x.send(:m)', "x.m(<<~T)\n  hi\nT\n"].each do |src|
      got = mutants(src, 'mix')
      got = got.reject { |m| m&.end_with?('; x.m).n', '; a.n))') } if ['x.m.n', 'x.m(a.n)'].include?(src) # the inner call
      assert_empty got.compact, src
    end
  end

  def test_calls_that_take_anything_are_not_given_more
    assert_equal [nil], mutants('x.push(a)', 'more')
    assert_equal [nil], mutants('x.include?(a)', 'type')
  end
end
