# frozen_string_literal: true

require_relative 'test_helper'

# What visible.rb writes for a definition and for an object of a class.
class VisibleTest < Minitest::Test
  MUTATOR = Module.new
  load(File.join(TestSupport::ROOT, 'mutators', 'visible.rb'), MUTATOR)
  VISIBLE = Object.new.extend(MUTATOR)
  EVERY_LINE = { coverage: Hash.new(1) }.freeze

  # Every program it can write for `src`, over many random seeds.
  def mutants(src, mode)
    Array.new(200) { |i| VISIBLE.send(:mutate, src, Random.new(i), EVERY_LINE, { mode: mode })&.first }.uniq
  end

  def test_a_definition_changes_its_visibility
    assert_equal ['class C; def m = 1; private :m; end', 'class C; def m = 1; private :m; public :m; end',
                  'class C; private def m = 1; end', 'class C; private def m(*) = :emi_decoy; public; def m = 1; end'],
                 mutants('class C; def m = 1; end', 'declare').grep_v(/protected/).sort
    assert_includes mutants('class C; def m = 1; end', 'declare'), 'class C; protected def m = 1; end'
  end

  def test_a_definition_that_is_left_alone
    ['def m = 1', 'class C; def self.m = 1; end', 'class C; def initialize = 1; end', "class C; def m = <<~A; end\n  a\nA\n"]
      .each { |src| assert_equal [nil], mutants(src, 'declare'), src }
  end

  def test_a_probe_calls_through_a_child_that_hides_the_method
    all = mutants("class C; def m = 1; end\nC.new(2)", 'probe')
    assert_includes all, "class C; def m = 1; end\nclass EmiV < C; private :m; end\n(begin; puts \"emi: m ran\" if (EmiV.new(2).m; true); " \
                         'rescue NoMethodError, NameError, TypeError; end; C.new(2))'
    assert(all.any? { |m| m.include?('class EmiV < C; protected def m = 1; end') }, 'a child with a definition of its own')
    assert(all.any? { |m| m.include?('[EmiV.new(2), 5][ARGV.size]') }, 'a receiver out of a mixed Array')
  end

  def test_a_probe_uses_the_syntax_that_calls_the_method
    { '+(o) = 1' => '(EmiV.new) + nil', 'deconstruct = [1]' => 'case EmiV.new; in [*]', 'succ = self' => '(emi_x..emi_x).to_a' }.each do |d, text|
      assert(mutants("class C; def #{d}; end\nC.new", 'probe').any? { |m| m.include?(text) }, text)
    end
    assert(mutants("class C; attr_reader :r; end\nC.new", 'probe').any? { |m| m.include?('public_method(:r)') }, 'a reader')
  end

  # CRuby stops every probe, so none of them prints.
  def test_no_probe_prints_in_cruby
    src = <<~'RUBY'
      class C
        include Comparable
        attr_reader :r
        def <=>(o) = 0
        def +(o) = 1
        def ==(o) = true
        def [](i) = i
        def succ = self
        def deconstruct = [1]
        def deconstruct_keys(k) = { a: 1 }
        def m = 1
      end
      C.new
    RUBY
    all = mutants(src, 'probe')
    assert_operator all.size, :>, 30
    Dir.mktmpdir do |dir|
      out = all.each_slice(20).flat_map do |some|
        some.each_with_index.map do |m, i|
          f = File.join(dir, "m#{i}.rb")
          File.write(f, m)
          IO.popen(['ruby', '--enable-frozen-string-literal', f], err: %i[child out])
        end.map { |io| io.read.tap { io.close } }
      end
      assert_equal [''], out.uniq
    end
  end

  def test_a_class_without_an_object_has_no_probe
    ['class C; def m = 1; end', "C = Struct.new(:a)\nC.new(1)", "class C; end\nC.new"].each { |src| assert_equal [nil], mutants(src, 'probe'), src }
  end
end
