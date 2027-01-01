# frozen_string_literal: true

require_relative 'test_helper'

# bin/spinel-emi and tools/triage.rb.
class CliTest < Minitest::Test
  include TestSupport

  def setup
    @tmp = Dir.mktmpdir('emi-test')
  end

  def teardown
    FileUtils.rm_rf(@tmp)
  end

  def test_help_lists_every_mutator_and_tool
    so, _, st = spinel_emi('help')
    assert st.success?
    Dir.glob(File.join(ROOT, '{mutators,tools}', '*.rb')).each do |f|
      name = File.basename(f, '.rb').tr('_', '-')
      assert_match(/^  #{Regexp.escape(name)} +\S.*[.?!]$/, so, "missing or incomplete help for #{name}")
    end
  end

  def test_no_command_prints_usage_and_fails
    so, _, st = spinel_emi
    refute st.success?
    assert_match(/\Ausage: spinel-emi COMMAND/, so)
  end

  def test_unknown_command_fails
    _, se, st = spinel_emi('no-such-command')
    refute st.success?
    assert_match(/unknown command 'no-such-command'/, se)
  end

  def test_a_command_takes_dashes_or_underscores_and_its_arguments
    out = write_case('wrong', 'seed-0', expected: "1\n2\n", got: "1\n3\n", edits: "x = nil\n")
    so, _, st = spinel_emi('triage', out)
    assert st.success?
    assert_includes so, %(wrong\tseed-0\tline 2: expected "2" got "3")
    %w[repr-split repr_split].each do |name|
      _, se, = spinel_emi(name)
      refute_match(/unknown command/, se, "#{name} should name tools/repr_split.rb")
    end
  end

  def test_triage_shows_the_first_c_error_of_a_build_case
    out = write_case('build', 'seed-1', err: "warning: x\nfoo.c:3: error: bad pointer\nspinel: C compilation failed\n",
                                        edits: "a\nb\n")
    so, = spinel_emi('triage', out)
    assert_equal "build\tseed-1\tfoo.c:3: error: bad pointer\n\t\ta | b\n", so
  end

  def test_triage_shows_stderr_of_a_crash
    out = write_case('stress_crash', 'seed-2', err: "\n--- stderr\n\n*** fault on the GC mark path\n", edits: "e\n")
    so, = spinel_emi('triage', out)
    assert_includes so, "stress_crash\tseed-2\t*** fault on the GC mark path"
  end

  private

  def write_case(tier, name, expected: nil, got: nil, err: '', edits: '')
    out = File.join(@tmp, 'out')
    d = File.join(out, tier, name)
    FileUtils.mkdir_p(d)
    File.write(File.join(d, 'edits.txt'), edits)
    File.write(File.join(d, 'err.txt'), err)
    File.write(File.join(d, 'expected.txt'), expected) if expected
    File.write(File.join(d, 'got.txt'), got) if got
    out
  end
end
