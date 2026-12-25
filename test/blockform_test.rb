# frozen_string_literal: true

require_relative 'test_helper'

# What blockform.rb writes for each shape of block.
class BlockformTest < Minitest::Test
  MUTATOR = Module.new
  load(File.join(TestSupport::ROOT, 'mutators', 'blockform.rb'), MUTATOR)
  BLOCKFORM = Object.new.extend(MUTATOR)
  EVERY_LINE = { coverage: Hash.new(1) }.freeze

  # Every program it can write for `src` with one edit, over a few random seeds; one line each.
  def mutants(src, mode)
    got = Array.new(60) { |i| BLOCKFORM.send(:mutate, src, Random.new(i), EVERY_LINE, { mode: mode, edits: 1 })&.first }
    got.uniq.map { |m| m&.tr("\n", ' ') }.sort_by(&:to_s)
  end

  {
    ['x.m { |v| v + 1 }', 'numbered'] => ['x.m { _1 + 1 }'],
    ['x.m { |a, b| b - a }', 'numbered'] => ['x.m { _2 - _1 }'],
    ['x.m { |v| v }', 'next'] => ['x.m { |v| next (v ) }'],
    ['x.m { 1 }', 'next'] => ['x.m { next (1 ) }'],
    ['x.m { |v| v }', 'rest'] => ['x.m { |*emi_a0| v = emi_a0[0]; v }'],
    ['x.m { |a, b| b }', 'destructure'] => ['x.m { |(a, *emi_r0)| b = *emi_r0; b }', 'x.m { |(a, b)| b }',
                                            'x.m { |emi_a0| a, b = emi_a0; b }'],
    ['x.m { |v| v }', 'more'] => ['x.m { |v = nil| v }', 'x.m { |v, &emi_b0| v }', 'x.m { |v, *| v }',
                                  'x.m { |v, emi_k0: 1| v }', 'x.m { |v, emi_o0 = 1| v }'],
    ['x.each { |a, b| b }', 'for'] => ['(for a, b in (x) do b end)'],
    ['3.times { |i| i }', 'for'] => ['(for i in 0...(3) do i end)'],
    ['x.select { |v| v }', 'iter'] => ['(x).partition { |v| (v ) }[0]', '(x).reject { |v| !(v ) }'],
    ['x.any? { |v| v }', 'iter'] => ['(!(x).none? { |v| v })']
  }.each do |(src, mode), want|
    define_method(:"test_#{mode}_#{src.inspect}") { assert_equal want, mutants(src, mode) }
  end

  def test_it_needs_ruby_3_4
    assert_equal [(RUBY_VERSION >= '3.4' ? 'x.m { it + it }' : nil)], mutants('x.m { |v| v + v }', 'it')
  end

  # `it` and `_1` cannot be written, nor read in a block inside.
  def test_implicit_parameters_need_a_body_that_only_reads
    ['x.m { |v| v += 1 }', 'x.m { |v| y.n { v } }', 'x.m { |v| 1 }', 'x.m { |v| f(v:) }'].each do |src|
      assert_equal [nil], mutants(src, 'numbered'), src
    end
  end

  # flat_map { [next 1] } would drop the Array around the answer.
  def test_a_body_that_jumps_keeps_its_iterator
    assert_equal [nil], mutants('x.map { |v| next 1 if v; v }', 'iter')
  end

  def test_other_calls_are_left_alone
    ['x.m', 'x.m(&b)', 'x.m { }', 'lambda { |v| v }', 'Class.new { 1 }', 'x.instance_eval { 1 }'].each do |src|
      assert_equal [nil], mutants(src, 'mix'), src
    end
  end
end
