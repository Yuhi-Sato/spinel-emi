# frozen_string_literal: true

require_relative 'test_helper'

# What scribble.rb writes for each shape of call.
class ScribbleTest < Minitest::Test
  MUTATOR = Module.new
  load(File.join(TestSupport::ROOT, 'mutators', 'scribble.rb'), MUTATOR)
  SCRIBBLE = Object.new.extend(MUTATOR)
  EVERY_LINE = { coverage: Hash.new(1) }.freeze
  HEAD = "a = x = b = nil\n"

  # Every program it can write for `src` with one edit, over many random seeds; the locals of HEAD are known.
  def mutants(src, mode)
    Array.new(120) do |i|
      SCRIBBLE.send(:mutate, HEAD + src, Random.new(i), EVERY_LINE, { mode: mode, edits: 1 })&.first&.delete_prefix(HEAD)
    end.uniq
  end

  def on_copy(of, call) = "(emi_t0 = #{of}.dup; abort if Module === emi_t0; emi_v0 = (#{call}); (begin; emi_t0.clear; rescue StandardError; end); emi_v0)"

  {
    ['x.m(a)', 'answer'] => '(begin; emi_t0 = (x.m(a)); emi_t0.clear; rescue StandardError; end; x.m(a))',
    ['x.m { |v| v }', 'answer'] => '(begin; emi_t0 = (x.m { |v| v }); emi_t0.clear; rescue StandardError; end; x.m { |v| v })'
  }.each do |(src, mode), want|
    define_method(:"test_#{mode}_#{src.inspect}") { assert_includes mutants(src, mode), want }
  end

  def test_receiver_and_argument_are_copied
    assert_includes mutants('x.m(a)', 'receiver'), on_copy('x', 'emi_t0.m(a)')
    assert_includes mutants('"é".m a', 'receiver'), on_copy('"é"', 'emi_t0.m a')
    assert_includes mutants('"é".m(a, 1)', 'argument'), on_copy('a', '"é".m(emi_t0, 1)')
  end

  def test_every_change_is_used
    assert_equal MUTATOR::CHANGES.size, mutants('x.m(a)', 'answer').size
  end

  def test_values_without_a_copy_are_left_alone
    assert_equal [nil], mutants('5.m(a)', 'receiver')
    assert_equal [nil], mutants('x.m(:a)', 'argument')
    assert_equal [nil], mutants('x.m', 'argument')
  end

  def test_other_calls_are_left_alone
    ['foo(1)', 'self.m(1)', 'K.m(1)', 'x.m(a.push(1))', 'x.m = 1', 'x[0]', 'x&.m', 'x.m(*a)', 'x.m(k: 1)', 'x.m(&b)',
     'x.m { break 1 }', 'x == a', 'x.m!', 'x.m?', 'x.send(:m)', 'x.push(a)', "x.m(<<~T)\n  hi\nT\n"].each do |src|
      assert_equal [nil], mutants(src, 'mix'), src
    end
  end
end
