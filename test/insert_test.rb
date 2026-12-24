# frozen_string_literal: true

require_relative 'test_helper'

# Which mixins of builtin modules insert.rb leaves out: those Spinel refuses to compile under the guard.
class InsertTest < Minitest::Test
  MUTATOR = Module.new
  load(File.join(TestSupport::ROOT, 'mutators', 'insert.rb'), MUTATOR)
  INSERT = Object.new.extend(MUTATOR)

  def refused?(stmt, guard, kind = :class) = INSERT.send(:refused_mixin?, stmt, guard, kind)

  def test_a_builtin_mixin_outside_the_ancestry_is_refused_under_every_guard_but_false
    ['include Comparable', 'extend Enumerable', 'prepend Kernel'].each do |stmt|
      %w[if unless modifier while case and each rescue].each { |g| assert refused?(stmt, g), "#{stmt} under #{g}" }
      refute refused?(stmt, 'false'), stmt
    end
  end

  def test_kernel_is_kept_where_spinel_takes_it
    refute refused?('include Kernel', 'if')
    assert refused?('include Kernel', 'if', :module)
    refute refused?('include Kernel', 'each', :module)
    refute refused?('extend Kernel', 'if')
    assert refused?('extend Kernel', 'modifier')
    assert refused?('extend Kernel', 'and')
  end

  def test_other_statements_are_kept
    ['include M', 'prepend M', 'x = nil', 'raise "x"', 'attr_accessor :a'].each { |stmt| refute refused?(stmt, 'if'), stmt }
  end

  def test_no_mutant_holds_a_refused_mixin
    src = "class K\n  def a = 1\n  def b = 2\nend\n"
    got = Array.new(400) do |i|
      INSERT.send(:mutate, src, Random.new(i), 1, { payload: 'new', guard: 'if' })&.last&.first
    end.compact
    assert(got.any? { |t| t.include?('extend Kernel') }, 'extend Kernel is still made')
    assert_empty got.grep(/(include|prepend|extend) (Comparable|Enumerable)|prepend Kernel/)
  end
end
