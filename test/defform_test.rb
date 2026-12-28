# frozen_string_literal: true

require_relative 'test_helper'

# What defform.rb writes for each kind of definition.
class DefformTest < Minitest::Test
  MUTATOR = Module.new
  load(File.join(TestSupport::ROOT, 'mutators', 'defform.rb'), MUTATOR)
  DEFFORM = Object.new.extend(MUTATOR)
  EVERY_LINE = { coverage: Hash.new(1) }.freeze

  # Every program it can write for `src` with one edit, over many random seeds.
  def programs(src, mode, cov = EVERY_LINE)
    Array.new(60) { |i| DEFFORM.send(:mutate, src, Random.new(i), cov, { mode: mode, edits: 1 })&.first }.uniq
  end

  # The same for a definition in a class body, without the class around it.
  def mutants(defn, mode) = programs("class É\n#{defn}\nend", mode).map { |m| m&.delete_prefix("class É\n")&.delete_suffix("\nend") }

  MOD = "module EmiM0; def m(a) = a\nend"
  {
    ['def m(a) = a', 'module'] => ["#{MOD}; include EmiM0", "#{MOD}; prepend EmiM0"],
    ['def m(a) = a', 'super'] => ["#{MOD}; include EmiM0; def m(...) = super", "#{MOD}; include EmiM0; def m(a) = super"],
    ['def m(a) = a', 'alias'] => ["def emi_d0(a) = a\nalias m emi_d0", "def emi_d0(a) = a\nalias_method :m, :emi_d0"],
    ['def m(a) = a', 'forward'] => ["def emi_d0(a) = a\nprivate :emi_d0\ndef m(...) = emi_d0(...)"],
    ['def m(a) = a', 'block'] => ["define_method(:m) { |a| a\n}"],
    ['def m a; a; end', 'return'] => ["def m(a)\nreturn (a\n)\nend"],
    ['def self.m(a) = a', 'singleton'] => ["class << self; def m(a) = a\nend", "#{MOD}; extend EmiM0",
                                           "define_singleton_method(:m) { |a| a\n}"],
    ['attr_reader :a, :b', 'attr'] => ["def a = @a\ndef b = @b"],
    ['attr_writer :a', 'attr'] => ["def a=(emi_v)\n@a = emi_v\nend"],
    ['attr_accessor :a', 'attr'] => ["def a = @a\ndef a=(emi_v)\n@a = emi_v\nend"]
  }.each do |(src, mode), want|
    define_method(:"test_#{mode}_#{src}") { assert_equal want.sort, mutants(src, mode).sort }
  end

  def test_only_return_is_for_a_top_level_method
    assert_equal ["def m()\nreturn (1\n)\nend"], programs('def m = 1', 'mix')
  end

  def test_definitions_a_form_would_break_are_left_alone
    assert_equal [nil], mutants('def m = yield(1)', 'block')
    assert_equal [nil], mutants('def initialize(a) = (@a = a)', 'block')
    assert_equal [nil], mutants('def each = yield(1)', 'alias')
    assert_equal [nil], mutants('def ==(o) = true', 'alias')
    ['def m = super', 'def m = @@a', 'def m = __method__', "def m = <<~T\n  hi\nT", 'def o.m = 1', 'attr_reader(*A)',
     'def m = 1 if A'].each { |src| assert_equal [nil], mutants(src, 'mix'), src }
  end

  def test_lines_that_did_not_run_are_left_alone
    assert_equal [nil], programs('def m = 1', 'mix', { coverage: {} })
  end
end
