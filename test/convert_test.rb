# frozen_string_literal: true

require_relative 'test_helper'

# What convert.rb writes for each kind of argument.
class ConvertTest < Minitest::Test
  MUTATOR = Module.new
  load(File.join(TestSupport::ROOT, 'mutators', 'convert.rb'), MUTATOR)
  CONVERT = Object.new.extend(MUTATOR)
  EVERY_LINE = { coverage: Hash.new(1) }.freeze
  HEAD = "# é\na = x = nil\n"

  # Every program it can write for `src` with one edit, over many random seeds: [helper class, text after HEAD].
  def mutants(src, mode)
    Array.new(60) do |i|
      m = CONVERT.send(:mutate, HEAD + src, Random.new(i), EVERY_LINE, { mode: mode, edits: 1 })&.first
      next unless m
      lines = m.lines
      assert_equal "# é\n", lines[0]
      [lines[1][/\Aclass (\w+)/, 1], lines[3..].join]
    end.uniq
  end

  {
    ['x.m(2)', 'int'] => [['EmiInt', 'x.m(EmiInt.new(2))']],
    ['x.m "é", 1', 'str'] => [['EmiStr', 'x.m EmiStr.new("é"), 1']],
    ['x.m([1])', 'ary'] => [['EmiAry', 'x.m(EmiAry.new([1]))']],
    ['x.m({ k: 1 })', 'hash'] => [['EmiHash', 'x.m(EmiHash.new({ k: 1 }))']],
    ['x.m(&:to_s)', 'proc'] => [['EmiPrc', 'x.m(&EmiPrc.new((:to_s).to_proc))']],
    ['x.m("s")', 'sub'] => [['EmiS', 'x.m(EmiS.new("s"))']],
    ['x.m([1])', 'sub'] => [['EmiA', 'x.m(EmiA.new([1]))']],
    ['x.m({ k: 1 })', 'sub'] => [['EmiH', 'x.m(EmiH.new.merge!({ k: 1 }))']],
    ['x.first(a)', 'mix'] => [['EmiInt', 'x.first(EmiInt.new(a))']],
    ['x.merge(a)', 'mix'] => [['EmiHash', 'x.merge(EmiHash.new(a))']]
  }.each do |(src, mode), want|
    define_method(:"test_#{mode}_#{src}") { assert_equal want, mutants(src, mode) }
  end

  def test_a_variable_is_tried_as_each_kind_the_method_takes
    assert_equal %w[EmiAry EmiStr], mutants('x.concat(a)', 'mix').map(&:first).sort
  end

  def test_other_arguments_are_left_alone
    ['foo(1)', 'x.m(a)', 'x.m(:s)', 'x.m(k: 1)', 'x.m(*a)', 'x == 1', 'x.send(:m, 1)', 'x.m { 1 }', 'x.m(&)',
     "x.m(<<~T)\n  hi\nT\n"].each do |src|
      src = "def f(&) = #{src}" if src.include?('(&)')
      assert_equal [nil], mutants(src, 'mix'), src
    end
  end
end
