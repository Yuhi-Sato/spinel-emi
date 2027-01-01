# frozen_string_literal: true

require_relative 'test_helper'

# Each mutator runs end to end over the fixture seeds, with test/support/fake_spinel standing in for Spinel.
class MutatorsTest < Minitest::Test
  include TestSupport
  parallelize_me! # each test has its own TMPDIR and out dir, and runs its mutator as a child process

  FIXTURE_ARGS = {
    'insert' => %w[--guard mix --payload all],
    'safepoint' => %w[--gc-stress no],
    'split' => %w[--mode split]
  }.freeze

  def setup
    @tmp = Dir.mktmpdir('emi-test')
  end

  def teardown
    FileUtils.rm_rf(@tmp)
  end

  # A compiler that answers as CRuby does: every mutant a mutator keeps must be ok, so a mutator that breaks a
  # program's meaning, or a harness error, shows here.
  Dir.glob(File.join(ROOT, 'mutators', '*.rb')).each do |path|
    name = File.basename(path, '.rb')
    args = FIXTURE_ARGS.fetch(name, [])
    define_method(:"test_#{name}_keeps_meaning_under_a_compiler_that_answers_right") do
      summary, out, so, se, st = run_mutator(name, '--limit', '3', '--mutants', '3', *args)
      assert st.success?, "#{name} failed:\n#{so}#{se}"
      assert File.exist?(File.join(out, 'summary.tsv')), 'summary.tsv'
      assert_equal 3, File.readlines(File.join(out, 'seeds.tsv')).size, 'one line per seed in seeds.tsv'
      refute summary.key?(:tool_error), "#{name}: tool_error\n#{se}"
      %i[seed_ruby_mismatch seed_nobuild seed_mismatch].each { |k| refute summary.key?(k), "#{name}: #{k}" }
      assert_empty cases(out), "#{name} kept a difference with a compiler that answers right"
      assert_operator summary[:ok].to_i, :>, 0, "#{name} made no mutant: #{summary}"
    end
  end

  def test_insert_is_repeatable_with_the_same_seed
    a, = run_mutator('insert', '--limit', '3', '--mutants', '3', out: File.join(@tmp, 'a'))
    b, = run_mutator('insert', '--limit', '3', '--mutants', '3', out: File.join(@tmp, 'b'))
    assert_equal a, b
  end

  # A compiler that goes wrong on every mutant (never on a seed): each kind of difference lands in its tier, with the
  # files a report reads.
  {
    'wrong' => 'wrong',
    'build' => 'build',
    'crash' => 'crash'
  }.each do |mode, tier|
    define_method(:"test_a_#{mode}_mutant_is_written_to_#{tier}") do
      summary, out, = run_mutator('insert', '--limit', '3', '--mutants', '2', '--guard', 'if', mode: mode)
      assert_equal 6, summary[tier.to_sym], summary.inspect
      dirs = cases(out)
      assert_equal 6, dirs.size
      assert(dirs.all? { |d| d.start_with?("#{tier}/") }, dirs.inspect)
      d = File.join(out, dirs.first)
      %w[orig.rb mutant.rb edits.txt err.txt expected.txt].each { |f| assert File.exist?(File.join(d, f)), f }
      assert_includes File.read(File.join(d, 'mutant.rb')), 'ARGV.size > 99'
      assert_equal File.read(File.join(d, 'got.txt')), "#{File.read(File.join(d, 'expected.txt'))}EXTRA\n" if tier == 'wrong'
    end
  end

  def test_parallel_run_counts_each_seed_once
    summary, out, _, err, status = run_mutator('insert', '--jobs', '3', '--mutants', '2', '--guard', 'if')
    assert status.success?, err
    seeds = Dir.glob(SEEDS)
    rows = File.readlines(File.join(out, 'seeds.tsv'), chomp: true)
    assert_equal seeds.map { |path| "#{path}\tok=2" }.sort, rows.sort
    assert_equal({ ok: seeds.size * 2 }, summary)
    assert_equal "ok=#{seeds.size * 2}", File.read(File.join(out, 'summary.tsv')).chomp.split("\t").last
  end

  def test_a_refused_mutant_is_counted_only
    summary, out, = run_mutator('insert', '--limit', '3', '--mutants', '2', '--guard', 'if', mode: 'refuse')
    assert_equal 6, summary[:refused]
    assert_empty cases(out)
  end

  def test_a_widening_difference_goes_to_widen_tier_with_warn_widen
    summary, out, = run_mutator('insert', '--limit', '3', '--mutants', '2', '--guard', 'if', '--warn-widen', 'yes',
                                mode: 'widen')
    assert_equal 6, summary[:widen_wrong], summary.inspect
    d = File.join(out, cases(out).first)
    assert_match(/widened to untyped/, File.read(File.join(d, 'widen.txt')))
    plain, = run_mutator('insert', '--limit', '3', '--mutants', '2', '--guard', 'if', mode: 'widen',
                                                                                     out: File.join(@tmp, 'plain'))
    assert_equal 6, plain[:wrong], 'without --warn-widen the same cases stay in wrong'
  end
end
