# frozen_string_literal: true

require_relative 'test_helper'

# What access.rb writes for each kind of name.
class AccessTest < Minitest::Test
  MUTATOR = Module.new
  load(File.join(TestSupport::ROOT, 'mutators', 'access.rb'), MUTATOR)
  ACCESS = Object.new.extend(MUTATOR)
  EVERY_LINE = { coverage: Hash.new(1) }.freeze

  # Every program it can write for `src`, over many random seeds.
  def mutants(src, mode)
    Array.new(60) { |i| ACCESS.send(:mutate, src, Random.new(i), EVERY_LINE, { mode: mode })&.first }.uniq
  end

  def test_a_constant_is_read
    src = "class C; end\nfoo C"
    assert_equal ['::C', 'Object.const_get(:C)', 'Object::C'], mutants(src, 'const').map { |m| m[/foo (.*)/, 1] }.sort
    assert_equal ['foo (M)::C', 'foo M.const_get(:C)'], mutants('foo M::C', 'const').sort
    assert_equal [nil], mutants('foo String', 'const'), 'not a constant of the program'
  end

  def test_a_constant_is_defined
    assert_equal ['1.times { Object.const_set(:C, (5)) }', 'C ||= 5', 'C, _ = [(5), 0]', 'Object::C = 5'],
                 mutants('C = 5', 'define').sort
    assert_equal [nil], mutants('class K; C = 5; end', 'define')
  end

  def test_an_ivar_is_read_and_written
    assert_equal ['foo instance_eval { @x }', 'foo instance_exec(0) { |emi_z| @x }', 'foo instance_variable_get(:@x)'],
                 mutants('foo @x', 'ivar').sort
    assert_equal ['(@x, _ = (1), 0; @x)', 'instance_variable_set(:@x, (1))'], mutants('@x = 1', 'write').sort
    assert_equal ['@x = @x + (1)'], mutants('@x += 1', 'write')
    assert_equal ['(@x || (@x = (1)))'], mutants('@x ||= 1', 'write')
  end

  def test_a_call_is_written_another_way
    assert_equal ['self.foo(1)'], mutants('foo(1)', 'self')
    assert_equal ['é&.foo(1)', 'é::foo(1)'], mutants('é.foo(1)', 'safe').sort, 'offsets are bytes'
    ['p 1', 'raise "a"', 'Integer("5")'].each { |src| assert_equal [nil], mutants(src, 'self'), src }
    ['x.y = 1', 'x + 1', 'x[1]'].each { |src| assert_equal [nil], mutants(src, 'safe'), src }
  end

  def test_a_heredoc_stays
    assert_equal [nil], mutants("@x = <<~A\n  a\nA\n", 'write')
  end
end
