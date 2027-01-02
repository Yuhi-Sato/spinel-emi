# frozen_string_literal: true

require_relative 'test_helper'

class OutlineTest < Minitest::Test
  OUTLINE = TestSupport.load_mutator('outline')

  def mutants(src, mode, seeds = 30) = TestSupport.sample_mutants(OUTLINE, src, mode, seeds: seeds).uniq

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

  def test_run_moves_statements_with_the_locals_they_need
    got = mutants("v = 1\nx = [v]\np x\n", 'run', 400)
    assert_includes got, "v = 1\ndef emi_f0(v)\nx = [v]\nx\nend\nx = emi_f0(v)\np x\n"
    assert_includes got, "v = 1\ndef emi_f0(v:)\nx = [v]\nx\nend\nx = emi_f0(v: v)\np x\n"
    assert_includes got, "v = 1\ndef emi_f0(v) = yield(v)\nx = emi_f0(v) { |v|\nx = [v]\nx\n}\np x\n"
    assert_includes got, "v = 1\nmodule EmiRun; def self.run(v)\nx = [v]\nx\nend; end\nx = EmiRun.run(v)\np x\n"
    assert_includes got, "v = 1\nclass EmiRun; def run(v)\nx = [v]\nx\nend; end\nx = EmiRun.new.run(v)\np x\n"
    assert_includes got, "def emi_f0()\nv = 1\nx = [v]\nx\nend\nx = emi_f0()\np x\n"
  end

  def test_run_in_a_method_puts_the_helper_after_it
    src = "class C\nprivate def m(a)\n@b = a\n@b + 1\nend\nend\n"
    assert_includes mutants(src, 'run', 400), "class C\nprivate def m(a)\nemi_f0(a)\n@b + 1\nend\ndef emi_f0(a)\n@b = a\nend\nend\n"
    src = "def self.m(a)\nb = a\nb + 1\nend\n"
    assert_includes mutants(src, 'run', 400), "def self.m(a)\nb = emi_f0(a)\nb + 1\nend\ndef self.emi_f0(a)\nb = a\nb\nend\n"
  end

  def test_run_returns_what_a_block_in_it_writes
    assert_includes mutants("n = 0\n[1].each { |i| n += i }\np n\n", 'run', 400),
                    "n = 0\ndef emi_f0(n)\n[1].each { |i| n += i }\nn\nend\nn = emi_f0(n)\np n\n"
  end

  def test_run_leaves_declarations_jumps_and_heredocs_alone
    ['def m = 1', 'class C; end', 'K = 1', 'alias a b', 'private', 'attr_reader :x', "p(<<~T)\n  hi\nT\n", 'binding'].each do |src|
      assert_equal [nil], mutants(src, 'run', 400), src
    end
    assert_equal [nil], mutants("def m\nreturn 1\nyield\nend", 'run', 400)
  end

  def test_mix_leaves_run_out
    refute(mutants("v = 1\nx = [v]\n", 'mix').any?)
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
