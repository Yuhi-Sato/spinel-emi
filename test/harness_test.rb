# frozen_string_literal: true

require_relative 'test_helper'

class HarnessTest < Minitest::Test
  include TestSupport

  def setup
    @tmp = Dir.mktmpdir('emi-test')
  end

  def teardown
    FileUtils.rm_rf(@tmp)
  end

  def write(name, body, mode: nil)
    path = File.join(@tmp, name)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, body)
    File.chmod(mode, path) if mode
    path
  end

  # --- splice

  def test_splice_applies_edits_by_byte_offset_in_any_order
    src = "a = 1\nb = 2\n"
    out = EMI.splice(src, [[6, 0, "x = 0\n"], [0, 1, 'aa']])
    assert_equal "aa = 1\nx = 0\nb = 2\n", out
  end

  def test_splice_counts_bytes_past_multibyte_characters
    src = "s = \"é\"\np s\n"
    off = src.b.index("\np")
    out = EMI.splice(src, [[off, 0, ' # ok']])
    assert_equal "s = \"é\" # ok\np s\n", out
    assert_equal Encoding::UTF_8, out.encoding
  end

  # --- new_widenings

  def test_new_widenings_compares_as_a_multiset
    seed = ['w: a', 'w: a', 'w: b']
    mutant = ['w: a', 'w: a', 'w: a', 'w: c', 'w: b']
    assert_equal ['w: a', 'w: c'], EMI.new_widenings(seed, mutant)
    assert_empty EMI.new_widenings(seed, ['w: b', 'w: a'])
  end

  # --- test_files / default_tests / seeds

  def test_test_files_reads_a_glob_or_an_at_file_relative_to_it
    a = write('seeds/a.rb', '')
    b = write('seeds/b.rb', '')
    assert_equal [a, b], EMI.test_files(File.join(@tmp, 'seeds', '*.rb')).sort
    list = write('list.txt', "seeds/b.rb\n\nseeds/a.rb\nseeds/b.rb\n")
    assert_equal [b, a], EMI.test_files("@#{list}")
  end

  def test_default_tests_is_test_dir_of_the_compilers_checkout
    bin = write('checkout/bin/spinel', "#!/bin/sh\n", mode: 0o755)
    link = File.join(@tmp, 'spinel')
    File.symlink(bin, link)
    with_env('SPINEL_TESTS' => nil) do
      assert_equal File.join(File.realpath(@tmp), 'checkout', 'test', '*.rb'), EMI.default_tests(link)
    end
    with_env('SPINEL_TESTS' => '/x/*.rb') { assert_equal '/x/*.rb', EMI.default_tests(link) }
  end

  def test_seeds_skip_what_the_harness_cannot_compare
    keep = %w[k1 k2 k3].map { |n| write("s/#{n}.rb", "p 1\n").tap { |f| write("s/#{n}.rb.expected", "1\n") } }
    write('s/no_expected.rb', "p 1\n")
    write('s/argv.rb', "p ARGV\n")
    write('s/argv.rb.expected', "[]\n")
    write('s/side.rb', "p 1\n")
    write('s/side.rb.expected', "1\n")
    write('s/side.rb.stdin', "x\n")
    opt = { tests: File.join(@tmp, 's', '*.rb'), limit: 10, seed: 1 }
    assert_equal keep.sort, EMI.seeds(opt).sort
    two = EMI.seeds(opt.merge(limit: 2))
    assert_equal 2, two.size
    assert_equal two, EMI.seeds(opt.merge(limit: 2)), 'the same --seed picks the same seeds'
  end

  # --- parse_opts

  def test_parse_opts_coerces_integers_and_dashes
    with_env('SPINEL' => nil) do
      opt = EMI.parse_opts(['--spinel', FAKE_SPINEL, '--tests', SEEDS, '--limit', '7', '--warn-widen', 'yes'],
                           mode: 'mix')
      assert_equal 7, opt[:limit]
      assert_equal 'yes', opt[:warn_widen]
      assert_equal 'mix', opt[:mode]
      assert_equal 3, opt[:mutants]
    end
  end

  def test_parse_opts_rejects_a_bare_word
    assert_raises(RuntimeError) { EMI.parse_opts(['limit', '3']) }
  end

  # --- run / gc_stress / coverage

  def test_run_captures_output_and_status
    so, se, st = EMI.run([RbConfig.ruby, '-e', 'puts 1; warn 2; exit 3'], 10)
    assert_equal "1\n", so
    assert_equal "2\n", se
    assert_equal 3, st.exitstatus
  end

  def test_run_kills_a_command_past_its_time
    t = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    _, _, st = EMI.run([RbConfig.ruby, '-e', 'sleep 30'], 0.5)
    assert_equal :timeout, st
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - t, :<, 10
  end

  def test_gc_stress_sorts_a_rerun_into_a_tier
    ok = write('ok', "#!/bin/sh\necho 1\n", mode: 0o755)
    _, _, plain = EMI.run([ok], 10)
    assert_nil EMI.gc_stress(ok, "1\n", plain).first
    assert_equal :stress_wrong, EMI.gc_stress(ok, "2\n", plain).first
    crash = write('crash', "#!/bin/sh\nif [ -n \"$SPINEL_GC_STRESS\" ]; then kill -SEGV $$; fi\necho 1\n", mode: 0o755)
    assert_equal :stress_crash, EMI.gc_stress(crash, "1\n", plain).first
  end

  def test_coverage_counts_the_lines_that_ran
    prog = write('cov.rb', "if 1 > 2\n  puts :dead\nend\nputs :live\n")
    cov = EMI.coverage(prog, @tmp)
    assert_equal 0, cov[2]
    assert_equal 1, cov[4]
  end

  private

  def with_env(vars)
    old = vars.to_h { |k, _| [k, ENV[k]] }
    vars.each { |k, v| ENV[k] = v }
    yield
  ensure
    old.each { |k, v| ENV[k] = v }
  end
end
