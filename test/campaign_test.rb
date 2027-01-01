# frozen_string_literal: true

require_relative 'test_helper'

# tools/campaign.rb: what it refuses, and one short campaign with the fake compiler.
class CampaignTest < Minitest::Test
  include TestSupport

  def git(*args) = system('git', '-C', @repo, '-c', 'user.name=t', '-c', 'user.email=t@example.com', *args, out: File::NULL, err: File::NULL) || flunk

  def setup
    super
    @repo = File.join(tmpdir, 'spinel')
    FileUtils.mkdir_p(File.join(@repo, 'test'))
    FileUtils.cp(FAKE_SPINEL, File.join(@repo, 'spinel'))
    File.write(File.join(@repo, 'Makefile'), "all:\n\t@true\n")
    git('init', '-q', '-b', 'master')
    git('add', '-A')
    git('commit', '-q', '-m', 'seed')
  end

  def campaign(*args) = spinel_emi('campaign', '--repo', @repo, '--out', File.join(tmpdir, 'out'), *args, env: { 'TMPDIR' => tmpdir })

  def test_runs_from_build_to_reduction_and_keeps_its_seed
    so, se, st = campaign('--hours', '0.0001', '--seed', '7')
    assert st.success?, se
    out = File.join(tmpdir, 'out')
    assert_includes so, "campaign: #{out}"
    log = File.read(File.join(out, 'campaign.log'))
    assert_match(/seed 7, mutators for 0.0001 hours$/, log)
    assert_match(/make: ok$/, log)
    assert_match(/--seed 7 /, log)
    assert_match(/reduced 0; finished$/, log)
    assert_empty Dir.glob(File.join(tmpdir, 'spinel-emi-campaign-*')).select { |d| File.directory?(d) }
  end

  def test_does_not_write_over_a_campaign
    FileUtils.mkdir_p(File.join(tmpdir, 'out'))
    File.write(File.join(tmpdir, 'out', 'campaign.log'), '')
    _, se, st = campaign
    refute st.success?
    assert_match(/holds a campaign already/, se)
  end

  def test_one_at_a_time_for_a_checkout
    File.open(File.join(tmpdir, "spinel-emi-campaign-#{@repo.tr('/', '_')}.lock"), 'w') do |lock|
      lock.flock(File::LOCK_EX)
      _, se, st = campaign
      refute st.success?
      assert_match(/another campaign is using/, se)
    end
  end

  def test_wants_a_clean_master
    File.write(File.join(@repo, 'Makefile'), "all:\n")
    assert_match(/has tracked changes/, campaign[1])
    git('checkout', '-q', '-b', 'topic')
    assert_match(/not master/, campaign[1])
  end

  def test_refuses_hours_that_are_no_time
    assert_match(/--hours takes/, campaign('--hours', '0')[1])
    assert_match(/--hours takes/, campaign('--hours', '23:00')[1])
  end
end
