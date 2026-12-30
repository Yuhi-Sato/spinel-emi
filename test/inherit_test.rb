# frozen_string_literal: true

require_relative 'test_helper'

# What inherit.rb writes for each kind of class and object.
class InheritTest < Minitest::Test
  MUTATOR = Module.new
  load(File.join(TestSupport::ROOT, 'mutators', 'inherit.rb'), MUTATOR)
  INHERIT = Object.new.extend(MUTATOR)
  EVERY_LINE = { coverage: Hash.new(1) }.freeze

  # Every program it can write for `src`, over many random seeds.
  def mutants(src, mode)
    Array.new(60) { |i| INHERIT.send(:mutate, src, Random.new(i), EVERY_LINE, { mode: mode })&.first }.uniq
  end

  def test_the_class_moves_to_a_parent
    src = 'class C < P; X = 1; def a = 2; end'
    assert_equal ['class EmiP < P; X = 1; def a = 2; end; class C < EmiP; end'], mutants(src, 'parent')
    assert_equal ['class EmiP < P; end; class C < EmiP; X = 1; def a = 2; end'], mutants(src, 'between')
    assert_equal ["class EmiP < P; X = 1\nend; class C < EmiP\n; def a = 2; end"], mutants(src, 'half')
    assert_equal ['class EmiP; end; class C < EmiP; end'], mutants('class C; end', 'between')
    assert_equal [nil], mutants('class C; end', 'parent')
    assert_equal [nil], mutants('class C; def a = 1; end', 'half')
  end

  def test_only_the_first_opening_of_a_class_gets_a_parent
    src = "class C; def a = 1; end\nclass C; def b = 1; end"
    assert_equal ["class EmiP; end; class C < EmiP; def a = 1; end\nclass C; def b = 1; end"], mutants(src, 'between')
  end

  def test_a_child_is_built_instead
    plain, named = mutants("class C; end\np C.new(1)", 'child').sort_by(&:size)
    assert_equal "class C; end; class EmiS < C; end\np EmiS.new(1)", plain
    assert_includes named, 'class EmiS < C; def self.name = "C"; end'
    assert_equal [nil], mutants('class C; def self.make = C.new; end', 'child'), 'EmiS is not there yet'
    assert_equal [nil], mutants('String.new("a")', 'child')
  end

  def test_an_object_gets_a_singleton_class
    assert_equal ['class C; end; c = C.new(1); def c.emi_own = 0; p c'], mutants('class C; end; c = C.new(1); p c', 'own')
  end

  def test_an_object_that_spinel_cannot_trace_is_left_alone
    ['class C; end; c = C.new; c = 1', 'class C; end; c = C.new; c ||= 1', 'class C; end; c, d = 1; c = C.new',
     'class C; end; p C.new', 's = String.new'].each { |src| assert_equal [nil], mutants(src, 'own'), src }
  end
end
