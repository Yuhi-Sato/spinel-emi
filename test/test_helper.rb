# frozen_string_literal: true

require 'minitest/autorun'
require 'fileutils'
require 'open3'
require 'rbconfig'
require 'tmpdir'
require_relative '../lib/harness'

module TestSupport
  ROOT = File.expand_path('..', __dir__)
  BIN = File.join(ROOT, 'bin', 'spinel-emi')
  FAKE_SPINEL = File.join(ROOT, 'test', 'support', 'fake_spinel')
  SEEDS = File.join(ROOT, 'test', 'fixtures', 'seeds', '*.rb')

  # Run bin/spinel-emi with this Ruby; [stdout, stderr, status].
  def spinel_emi(*args, env: {})
    Open3.capture3(env, RbConfig.ruby, BIN, *args)
  end

  # Run a mutator over the fixture seeds with the fake compiler; [summary hash, out dir, stdout, stderr, status].
  def run_mutator(name, *args, mode: 'pass', out: nil)
    out ||= File.join(@tmp, name)
    so, se, st = spinel_emi(name, '--spinel', FAKE_SPINEL, '--tests', SEEDS, '--jobs', '1', '--seed', '1', '--out', out,
                            *args, env: { 'FAKE_SPINEL_MODE' => mode, 'TMPDIR' => @tmp })
    summary = so.lines.last.to_s.split.to_h { |kv| k, v = kv.split('=', 2); [k.to_sym, v.to_i] }
    [summary, out, so, se, st]
  end

  # The case directories a run wrote, as "tier/seed-n".
  def cases(out)
    Dir.glob(File.join(out, '*', '*/')).map { |d| d.delete_prefix("#{out}/").chomp('/') }.sort
  end
end
