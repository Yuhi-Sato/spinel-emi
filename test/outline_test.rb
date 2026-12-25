# frozen_string_literal: true

require_relative 'test_helper'

# What outline.rb writes for each shape of call.
class OutlineTest < Minitest::Test
  MUTATOR = Module.new
  load(File.join(TestSupport::ROOT, 'mutators', 'outline.rb'), MUTATOR)
  OUTLINE = Object.new.extend(MUTATOR)
  EVERY_LINE = { coverage: Hash.new(1) }.freeze

  # Every program it can write for `src` with one edit, over a few random seeds.
  def mutants(src, mode)
    Array.new(30) { |i| OUTLINE.send(:mutate, src, Random.new(i), EVERY_LINE, { mode: mode, edits: 1 })&.first }.uniq
  end

  {
    ['x.m(a)', 'def'] => "def emi_f0(emi_r, emi_a0) = emi_r.m(emi_a0)\nemi_f0(x, a)",
    ['x.m', 'def'] => "def emi_f0(emi_r) = emi_r.m\nemi_f0(x)",
    ['x[i]', 'def'] => "def emi_f0(emi_r, emi_a0) = emi_r[emi_a0]\nemi_f0(x, i)",
    ['a + b', 'def'] => "def emi_f0(emi_r, emi_a0) = emi_r + emi_a0\nemi_f0(a, b)",
    ['-x', 'def'] => "def emi_f0(emi_r) = -emi_r\nemi_f0(x)",
    ['x.m a, 1', 'kw'] => "def emi_f0(emi_r:, emi_a0:, emi_a1:) = emi_r.m(emi_a0, emi_a1)\nemi_f0(emi_r: (x), emi_a0: (a), emi_a1: (1))",
    ['x.m(a, 1)', 'rest'] => "def emi_f0(emi_r, *emi_a) = emi_r.m(*emi_a)\nemi_f0(x, a, 1)",
    ['x.m(a)', 'forward'] => "def emi_f0(emi_r, ...) = emi_r.m(...)\nemi_f0(x, a)",
    ['x.m(a)', 'lambda'] => '->(emi_r, emi_a0) { emi_r.m(emi_a0) }.call(x, a)',
    ['x.m(a)', 'obj'] => 'class EmiCall0; def initialize(emi_r, emi_a0); @emi_r = emi_r; @emi_a0 = emi_a0; end; ' \
                         "def run = @emi_r.m(@emi_a0); end\nEmiCall0.new(x, a).run"
  }.each do |(src, mode), want|
    define_method(:"test_#{mode}_#{src.inspect}") { assert_equal [want], mutants(src, mode) }
  end

  def test_a_block_is_passed_yielded_or_called
    assert_equal ["def emi_f0(emi_r, emi_a0) = emi_r.m(emi_a0) { |emi_v0, emi_v1| yield(emi_v0, emi_v1) }\nemi_f0(x, a) { |k, v| v }",
                  "def emi_f0(emi_r, emi_a0, &emi_b) = emi_r.m(emi_a0) { |emi_v0, emi_v1| emi_b.call(emi_v0, emi_v1) }\nemi_f0(x, a) { |k, v| v }",
                  "def emi_f0(emi_r, emi_a0, &emi_b) = emi_r.m(emi_a0, &emi_b)\nemi_f0(x, a) { |k, v| v }"],
                 mutants('x.m(a) { |k, v| v }', 'block').sort
  end

  def test_helpers_go_after_the_comments_at_the_top
    assert_equal ["# frozen_string_literal: false\n\ndef emi_f0(emi_r) = emi_r.m\nemi_f0(x)\n"],
                 mutants("# frozen_string_literal: false\n\nx.m\n", 'def')
  end

  def test_other_calls_are_left_alone
    ['foo(1)', 'self.m(1)', 'K.m(1)', 'A::B.new', 'x.class.name', 'x.m = 1', 'x[0] = 1', 'x&.m', 'x.m(*a)', 'x.m(k: 1)',
     'x.m(&b)', 'x.m { break 1 }', '2 ** 70', 'x.lazy', 'x.send(:m)', "x.m(<<~T)\n  hi\nT\n"].each do |src|
      assert_equal [nil], mutants(src, 'mix'), src
    end
  end
end
