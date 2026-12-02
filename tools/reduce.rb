# Reduce the mutants of an output directory with Spinel's `spinel-reduce`, keeping the kind of difference.
#
# ruby tools/reduce.rb [--spinel PATH] out/pollute/wrong/foo-0 [more case dirs]
#
# Each case dir's `mutant.rb` is reduced to `min.rb` in the same dir. The candidate stays interesting while CRuby runs it
# cleanly and Spinel still differs the same way as the case's tier:
#   wrong    Spinel's build runs and prints other than CRuby
#   build    the C does not compile, with the case's first C error message
#   crash    Spinel's build dies of a signal
#   timeout  Spinel's build hangs where CRuby does not
#   stress_crash, stress_wrong
#            the plain run answers right, and the run under GC stress (EMI::GC_STRESS) dies of a signal, or prints or
#            ends otherwise
#
# `spinel-reduce` is the one next to the compiler (bin/spinel-reduce of the checkout).
require 'tmpdir'
require_relative '../lib/harness'

# An output with object addresses (`#<Foo:0x00007f...>`) blanked out. A candidate that only now prints an object
# differs from CRuby in its address alone; without this the reduction drifts to such a candidate.
def unaddressed(out) = out.to_s.gsub(/0x\h{8,16}/, '0x')

# The oracle `spinel-reduce` runs on each candidate: exit 0 while it is still interesting.
def check(tier, file, spinel)
  ro, re, rs = EMI.run([*EMI::RUBY, file], 20)
  return false if rs == :timeout || !rs.success? || re =~ /warning/
  Dir.mktmpdir('emi-reduce') do |d|
    bin = File.join(d, 'm')
    _, ce, cs = EMI.run([spinel, file, '-o', bin], 120)
    return false if cs == :timeout
    built = cs.success? && File.exist?(bin)
    if tier == 'build'
      pat = ENV['EMI_REDUCE_ERROR'].to_s
      return !built && ce !~ /^spinel: \S+\.rb:\d+:/ && ce.include?(pat)
    end
    return false unless built
    so, _, ss = EMI.run([bin], tier == 'timeout' ? 20 : 30)
    case tier
    when 'timeout' then ss == :timeout
    when 'crash' then ss != :timeout && ss.signaled?
    when 'stress_crash', 'stress_wrong'
      # The plain run answers right; only the run under GC stress does not (as EMI.gc_stress sorts it).
      return false if ss == :timeout || ss.signaled? || unaddressed(so) != unaddressed(ro)
      go, _, gs = EMI.run([bin], 60, env: EMI::GC_STRESS)
      next false if gs == :timeout
      tier == 'stress_crash' ? gs.signaled? : !gs.signaled? && (go != so || gs.to_i != ss.to_i)
    else ss != :timeout && !ss.signaled? && unaddressed(so) != unaddressed(ro)
    end
  end
end

# The message of the case's first C error, without the file and line that change as the program shrinks.
def build_error(dir)
  line = File.read(File.join(dir, 'err.txt')).lines.grep(/ error: /).first.to_s
  line.split(' error: ', 2)[1].to_s.strip
end

# Answers whether min.rb was written; a case that cannot be reduced is reported and the next one is tried.
def reduce(dir, spinel, reducer)
  tier = File.basename(File.dirname(dir))
  return warn("#{dir}: no reduction for tier #{tier}") unless %w[wrong build crash timeout stress_crash stress_wrong].include?(tier)
  ENV['EMI_REDUCE_ERROR'] = build_error(dir) if tier == 'build'
  oracle = "ruby #{File.expand_path(__FILE__)} --check #{tier} --spinel #{File.expand_path(spinel)} {}"
  mutant = File.join(dir, 'mutant.rb')
  min = File.join(dir, 'min.rb')
  return warn("#{dir}: mutant.rb is not interesting now") unless check(tier, mutant, spinel)
  # spinel-reduce names its working copy after the input's basename (always mutant.rb) under $TMPDIR, so runs that
  # share a TMPDIR overwrite each other's candidates; give each run its own.
  ok = Dir.mktmpdir('emi-reduce-run') do |tmp|
    system({ 'SPINEL' => spinel, 'TMPDIR' => tmp }, reducer, '--oracle-cmd', oracle, '-o', min, mutant)
  end
  return warn("#{dir}: spinel-reduce failed") unless ok
  puts "#{dir}: #{File.readlines(mutant).size} -> #{File.readlines(min).size} lines"
  true
end

args = ARGV.dup
spinel = nil
tier = nil
dirs = []
until args.empty?
  case (a = args.shift)
  when '--spinel' then spinel = args.shift
  when '--check' then tier = args.shift
  else dirs << a
  end
end
spinel ||= EMI.default_spinel or abort 'spinel not found: pass --spinel PATH or set SPINEL'
exit(check(tier, dirs.first, spinel) ? 0 : 1) if tier
abort 'usage: ruby tools/reduce.rb [--spinel PATH] CASE_DIR...' if dirs.empty?
# The spinel-reduce next to the compiler itself, also when `spinel` is a symlink on PATH.
reducer = File.join(File.dirname(File.realpath(spinel)), 'spinel-reduce')
abort "#{reducer} not found" unless File.executable?(reducer)
failed = dirs.reject { |d| reduce(d.chomp('/'), spinel, reducer) }
abort "#{failed.size} of #{dirs.size} not reduced: #{failed.join(' ')}" unless failed.empty?
