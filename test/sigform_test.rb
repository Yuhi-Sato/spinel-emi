# frozen_string_literal: true

require_relative 'test_helper'

# What sigform.rb writes for each kind of method.
class SigformTest < Minitest::Test
  SIGFORM = TestSupport.load_mutator('sigform')

  def mutants(src, mode) = TestSupport.sample_mutants(SIGFORM, src, mode, seeds: 80).uniq

  {
    'opt' => ['def m(a = nil, b = nil) a end', 'def m(a, b = raise(ArgumentError)) a end'],
    'rest' => ['def m(*emi_r); a, b = emi_r;  a end', 'def m(*emi_r); a = emi_r[0]; b = emi_r[1];  a end',
               'def m(*emi_r); a = emi_r.fetch(0); b = emi_r.fetch(1);  a end'],
    'post' => ['def m(*, a, b) a end', 'def m(*emi_r, a, b) a end', 'def m(emi_o = 1, a, b) a end'],
    'extra' => ['def m(a, b, *) a end', 'def m(a, b, emi_o = 1) a end', 'def m(a, b, emi_k: 1) a end',
                'def m(a, b, **emi_k) a end'],
    'copy' => ['def m(emi_a, emi_b); a = emi_a; b = emi_b;  a end']
  }.each do |mode, want|
    define_method(:"test_#{mode}") { assert_equal want.sort, mutants('def m(a, b) a end', mode).sort }
  end

  def test_kw_changes_every_call
    want = ['def m(a:, b:) = a; m(a: 1, b: 2); x.m(a: 3, b: m(a: 4, b: 5))',
            'def m(a: nil, b: nil) = a; m(a: 1, b: 2); x.m(a: 3, b: m(a: 4, b: 5))']
    assert_equal want.sort, mutants('def m(a, b) = a; m(1, 2); x.m(3, m(4, 5))', 'kw').sort
    assert_includes mutants("def m(a) a end\nm(1)", 'kw'), "def m(**emi_k); a = emi_k[:a];  a end\nm(a: 1)"
  end

  def test_one_parameter_and_a_block_parameter
    assert_includes mutants('def m(a, &b) a end', 'rest'), 'def m(*emi_r, &b); a, = emi_r;  a end'
    assert_includes mutants('def m(a, &b) a end', 'extra'), 'def m(a, *, &b) a end'
  end

  def test_kw_leaves_names_it_cannot_follow
    ['def m(a) = a', 'def m(a) = a; m(*x)', 'def m(a) = a; m(k: 1)', 'def m(a) = a; m(1); send(:m, 1)',
     'def m(a) = a; m(1); def x.m(a) = a', 'def m(a) = a; m(1); def n = super', 'def ==(a) = a; x == 1',
     'def coerce(a) = a; x.coerce(1)'].each { |src| assert_equal [nil], mutants(src, 'kw'), src }
  end

  def test_other_methods_are_left_alone
    ['def m = 1', 'def m() = 1', 'def m a; end', 'def m(a = 1) = a', 'def m(a, *b) = a', 'def m((a, b)) = a',
     'def m(a, k: 1) = a', 'def m(...) = n(...)'].each { |src| assert_equal [nil], mutants(src, 'mix'), src }
  end

  def test_methods_ruby_calls_are_picked_more_often
    src = "#{Array.new(9) { |i| "def m#{i}(a) = a\n" }.join}def ===(a) = a\n"
    picks = Array.new(200) do |i|
      SIGFORM.send(:mutate, src, Random.new(i), TestSupport::EVERY_LINE, { mode: 'extra', edits: 1 }).last[0]
    end
    assert_operator picks.count { |d| d.include?('===(') }, :>, 70
  end
end
