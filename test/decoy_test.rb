# frozen_string_literal: true

require_relative 'test_helper'

# What decoy.rb writes for each kind of definition.
class DecoyTest < Minitest::Test
  MUTATOR = Module.new
  load(File.join(TestSupport::ROOT, 'mutators', 'decoy.rb'), MUTATOR)
  DECOY = Object.new.extend(MUTATOR)
  EVERY_LINE = { coverage: Hash.new(1) }.freeze

  # Every program it can write for `src`, over many random seeds.
  def mutants(src, mode)
    Array.new(60) { |i| DECOY.send(:mutate, src, Random.new(i), EVERY_LINE, { mode: mode })&.first }.uniq
  end

  def test_the_decoy_is_written_over
    src = 'def m(a, b = 1) = a'
    assert_equal ["def m(a, b = 1); :emi_decoy; end; #{src}", "private def m(a, b = 1); :emi_decoy; end; #{src}"],
                 mutants(src, 'over').sort
    assert_equal ["def m(a, b = 1); :emi_decoy; end; #{src}; def m(a, b = 1); :emi_decoy; end; #{src}"],
                 mutants(src, 'again')
    assert_equal ["def m(a, b = 1); :emi_decoy; end; alias emi_old m; #{src}"], mutants(src, 'alias')
    assert_equal ["def m(a, b = 1); :emi_decoy; end; undef m; #{src}"], mutants(src, 'undef')
  end

  def test_a_class_method_gets_a_decoy_of_its_kind
    src = "class C\ndef self.m = 1\nend"
    assert_includes mutants(src, 'over'), "class C\ndef self.m(); :emi_decoy; end; private_class_method :m; def self.m = 1\nend"
    assert_equal ["class C\ndef self.m(); :emi_decoy; end; class << self; undef m; end; def self.m = 1\nend"],
                 mutants(src, 'undef')
    assert_equal ["class C\nclass << self; attr_reader :m; end; def self.m = 1\nend"], mutants(src, 'attr')
    assert_includes mutants(src, 'above'), "class C\nmodule EmiD; def m(); :emi_decoy; end; end; extend EmiD; def self.m = 1\nend"
  end

  def test_the_decoy_is_above_or_below
    src = "class C < P\ndef m = 1\nend"
    above = mutants(src, 'above')
    assert_equal 3, above.size
    assert_includes above, "class Object; def m(); :emi_decoy; end; end\n#{src}"
    assert_includes above, "class C < P\nmodule EmiD; def m(); :emi_decoy; end; end; include EmiD; def m = 1\nend"
    assert_includes above, "class EmiP < P; def m(); :emi_decoy; end; end; class C < EmiP\ndef m = 1\nend"
    assert_equal ["#{src}; class EmiS < C; def m(); :emi_decoy; end; end; EmiS.allocate"], mutants(src, 'below')
  end

  def test_what_is_left_alone
    assert_equal [nil], mutants('private def m = 1', 'over')
    assert_equal [nil], mutants("class C\ndef m = super\nend", 'above')
    assert_equal [nil], mutants('def o.m = 1', 'over')
    assert_equal [nil], mutants("class C\ndef m? = 1\nend", 'attr')
    assert_equal [nil], mutants('def m = 1', 'attr')
    assert_equal 2, mutants("class C\nend\nclass C\ndef m = 1\nend", 'above').size, 'no parent for a reopened class'
  end
end
