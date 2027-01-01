# frozen_string_literal: true

require_relative 'test_helper'
require_relative '../tools/ledger'

# tools/ledger.rb: the known bugs most like a new one, one for each cause.
class LedgerTest < Minitest::Test
  TOOL = File.expand_path('../tools/ledger.rb', __dir__)

  def print_of(name, cure) = { 'case' => name, 'tier' => 'raise', 'size' => 1, 'marks' => { 'error' => ["message #{name}"], 'cure' => [cure], 'code' => ['x'] } }

  def known(issue, cure, fix = nil, closed: true) = EMI::Ledger.entry(print_of('old', cure), issue: issue, title: "title #{issue}", program: "p #{issue}\n", fix: fix, closed: closed)

  def test_shows_one_bug_of_each_cause
    bugs = [known(1, 'block', 'abc'), known(2, 'block', 'abc'), known(3, 'block'), known(4, 'send')]
    _, _, _, old = EMI::Ledger.near([print_of('new', 'block')], bugs, count: 3).first
    assert_equal [1, 3, 4], old.map { |j, *| bugs[j - 1]['issue'] }
    assert_equal [2], old.first.last
  end

  def test_lists_open_bugs_apart
    bugs = [known(1, 'block'), known(2, 'send', closed: false), known(3, 'send', 'abc', closed: false)]
    _, _, open, closed = EMI::Ledger.near([print_of('new', 'block')], bugs).first
    assert_equal [2], open.map { |j, *| bugs[j - 1]['issue'] }
    assert_equal [1, 3], closed.map { |j, *| bugs[j - 1]['issue'] }
  end

  def test_keeps_no_c_marks
    refute_includes known(1, 'block')['marks'], 'code'
  end

  def test_reads_fixes_from_a_log
    Dir.mktmpdir do |dir|
      git = ->(*args) { system('git', '-C', dir, '-c', 'user.name=t', '-c', 'user.email=t@example.com', *args, out: File::NULL) or flunk }
      git['init', '-q']
      git['commit', '-q', '--allow-empty', '-m', "One\n\nFixes #7, #8\nFixes #9\nSee #10"]
      assert_equal [7, 8, 9], EMI::Ledger.fixes(dir).keys.sort
    end
  end

  def test_add_then_near
    Dir.mktmpdir do |dir|
      old, new = %w[old new].map { |n| File.join(dir, "#{n}.rb").tap { |f| File.write(f, "p :#{n}\n") } }
      prints, ledger = File.join(dir, 'f.jsonl'), File.join(dir, 'l.jsonl')
      File.write(prints, [old, new].map { |f| JSON.generate(print_of(f, 'block')) + "\n" }.join)
      _, err, status = Open3.capture3(RbConfig.ruby, TOOL, 'add', '--to', ledger, '--issue', '12', '--title', 'Old one', '--fingerprints', prints, old)
      assert status.success?, err
      out, err, status = Open3.capture3(RbConfig.ruby, TOOL, 'near', '--ledger', ledger, '--ledger', File.join(dir, 'none'), prints)
      assert status.success?, err
      assert_includes out, "## #{new}"
      assert_includes out, 'open 1: #12, likeness'
      assert_includes out, "p :old\n"
    end
  end
end
