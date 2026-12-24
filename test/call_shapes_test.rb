# frozen_string_literal: true

require_relative 'test_helper'

# What indirect.rb and ignored_block.rb write for each shape of call.
class CallShapesTest < Minitest::Test
  # A mutator's file, loaded into a module of its own (every mutator defines `mutate`).
  def self.load_mutator(name)
    mod = Module.new
    load(File.join(TestSupport::ROOT, 'mutators', "#{name}.rb"), mod)
    Object.new.extend(mod)
  end

  INDIRECT = load_mutator('indirect')
  IGNORED_BLOCK = load_mutator('ignored_block')
  EVERY_LINE = { coverage: Hash.new(1) }.freeze

  # Every program `mutator` can write for `src` with one edit, over a few random seeds.
  def mutants(mutator, src, mode)
    Array.new(20) { |i| mutator.send(:mutate, src, Random.new(i), EVERY_LINE, { mode: mode, edits: 1 })&.first }.uniq
  end

  {
    'x.m' => 'x.method(:m).call()',
    'x.m(a, k: 1) { |v| v }' => 'x.method(:m).call(a, k: 1) { |v| v }',
    'x.m a, b' => 'x.method(:m).call a, b',
    'x&.m(&b)' => 'x&.method(:m)&.call(&b)',
    'x[i, 2]' => 'x.method(:[]).call(i, 2)',
    'a + b' => '(a ).method(:+).call( b)',
    '-x' => '(x).method(:-@).call()',
    "x.m(<<~T, 1)\n  hi\nT\n" => "x.method(:m).call(<<~T, 1)\n  hi\nT\n"
  }.each do |src, want|
    define_method(:"test_indirect_method_#{src.inspect}") { assert_equal [want], mutants(INDIRECT, src, 'method') }
  end

  def test_indirect_send_passes_the_name_first
    assert_equal ['x.__send__(:m, a)', 'x.public_send(:m, a)', 'x.send(:m, a)'], mutants(INDIRECT, 'x.m(a)', 'send').sort
    assert_includes mutants(INDIRECT, 'x.m a', 'send'), 'x.public_send :m, a'
    assert_includes mutants(INDIRECT, 'x.m(&b)', 'send'), 'x.public_send(:m, &b)'
  end

  def test_indirect_name_picks_the_name_at_run_time
    got = mutants(INDIRECT, 'x.m(a)', 'name')
    assert_includes got, 'x.public_send([:m, :itself][ARGV.size], a)'
    assert_includes got, 'x.public_send((ARGV.empty? ? :m : :itself), a)'
  end

  def test_indirect_leaves_other_calls_alone
    ['foo(1)', 'K.new(1)', 'K.include(M)', 'Data.define(:a)', 'x.m = 1', 'x[0] = 1', 'x.(1)'].each do |src|
      assert_equal [nil], mutants(INDIRECT, src, 'mix'), src
    end
  end

  {
    'x.m' => ['x.m { }', 'x.m(&nil)'],
    'x.m()' => ['x.m() { }', 'x.m(&nil)'],
    'x&.m(a)' => ['x&.m(a) { }', 'x&.m(a, &nil)'],
    'foo(1)' => ['foo(1) { }', 'foo(1, &nil)']
  }.each do |src, (empty, null)|
    define_method(:"test_ignored_block_#{src.inspect}") do
      assert_equal [empty], mutants(IGNORED_BLOCK, src, 'empty')
      assert_equal [null], mutants(IGNORED_BLOCK, src, 'nil')
    end
  end

  def test_ignored_block_forms_with_a_body
    assert_equal ['x.m { |emi_b| emi_b }'], mutants(IGNORED_BLOCK, 'x.m', 'value')
    assert_equal ['x.m { |*| break 9 }'], mutants(IGNORED_BLOCK, 'x.m', 'break')
  end

  # `x.m a { }` would give the block to `a`; the others have one, or cannot take one.
  def test_ignored_block_leaves_other_calls_alone
    ['x.m a', 'x.m { 1 }', 'x.m(&b)', 'a + b', 'x[0]', 'x.m = 1', '-x'].each do |src|
      assert_equal [nil], mutants(IGNORED_BLOCK, src, 'mix'), src
    end
  end
end
