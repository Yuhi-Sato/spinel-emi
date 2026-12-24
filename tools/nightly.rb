# One night's run: update and build Spinel, run the mutators in turn until a deadline, then triage and reduce what
# they found, for a report (and issues upstream) the next step writes.
#
# ruby tools/nightly.rb [--repo ~/spinel] [--until 23:00] [--jobs 6] [--limit 150] [--max-reduce 15] [--out DIR]
#
# Every mutator runs with `--warn-widen yes`: a difference whose mutant widens a parameter or return to untyped
# (Spinel's --warn-widen) goes to widen_<tier> and is counted, not reduced. widen.rb itself is left out, since widening
# is all it does. The seed of each run is the date, so a night can be run again.
#
# Writes OUT/spinel-sha.txt, OUT/<mutator>/ (each mutator's output), OUT/triage.txt and OUT/reduced.txt (the case
# dirs whose min.rb was written, one case per seed and tier).
require 'fileutils'
require 'time'
require_relative '../lib/harness'

ROOT = EMI::ROOT
MUTATORS = [
  %w[insert --payload all --guard mix],
  %w[valuse --mode mix],
  %w[indirect --mode mix],
  %w[ignored_block --mode mix],
  %w[delete],
  %w[split --mode split],
  %w[live --mode mix],
  %w[pollute --names mix],
  %w[reorder],
  %w[rename --kind mix],
  %w[safepoint],
  %w[split --mode merge]
].freeze
REDUCE_TIERS = %w[wrong build crash timeout].freeze

opt = { repo: File.expand_path('~/spinel'), until: '23:00', jobs: '6', out: nil, limit: '150', max_reduce: '15' }
args = ARGV.dup
until args.empty?
  k = args.shift
  opt[k.delete_prefix('--').tr('-', '_').to_sym] = args.shift
end
date = Time.now.strftime('%Y-%m-%d')
out = File.expand_path(opt[:out] || File.join(ROOT, 'out', 'nightly', date))
FileUtils.mkdir_p(out)
log = File.open(File.join(out, 'nightly.log'), 'a')
say = ->(s) { log.puts("#{Time.now.strftime('%H:%M:%S')} #{s}"); log.flush }

h, m = opt[:until].split(':').map(&:to_i)
deadline = Time.new(Time.now.year, Time.now.month, Time.now.day, h, m)
deadline += 86_400 if deadline < Time.now - 3600

# Update and build Spinel. A failed build keeps the binary of the last build that worked.
spinel = File.join(opt[:repo], 'spinel')
Dir.chdir(opt[:repo]) do
  say["git pull: #{`git pull -q --ff-only 2>&1`.strip}"]
  ok = system('make -j8 > build.log 2>&1')
  say["make: #{ok ? 'ok' : 'FAILED (see build.log)'}"]
end
abort 'no spinel binary' unless File.executable?(spinel)
sha = Dir.chdir(opt[:repo]) { `git rev-parse HEAD`.strip }
File.write(File.join(out, 'spinel-sha.txt'), "#{sha}\n")
say["spinel #{sha}"]

# The mutators in turn, each with a fresh seed, until the deadline (a run in progress is killed there).
seed = date.delete('-').to_i % 100_000
i = 0
while Time.now < deadline - 300
  tool, *rest = MUTATORS[i % MUTATORS.size]
  name = [tool, *rest.each_slice(2).map(&:last), i / MUTATORS.size].join('-')
  dir = File.join(out, name)
  cmd = ['ruby', File.join(ROOT, 'mutators', "#{tool}.rb"), *rest, '--spinel', spinel, '--limit', opt[:limit],
         '--mutants', '3', '--jobs', opt[:jobs], '--seed', (seed + i).to_s, '--warn-widen', 'yes', '--out', dir]
  say["start #{cmd[1..].join(' ')}"]
  pid = Process.spawn(*cmd, out: [File.join(out, "#{name}.stdout"), 'a'], err: '/dev/null', pgroup: true)
  done = nil
  until (done = Process.wait(pid, Process::WNOHANG))
    break if Time.now >= deadline
    sleep 10
  end
  unless done
    Process.kill('KILL', -pid) rescue nil
    Process.wait(pid) rescue nil
    say["killed #{name} at the deadline"]
    break
  end
  say["done #{name}: #{File.read(File.join(out, "#{name}.stdout")).lines.last.to_s.strip}"]
  i += 1
end

# Triage everything, then reduce one case per seed and tier (widen_* and stress_* are left as they are).
File.write(File.join(out, 'triage.txt'),
           `ruby #{File.join(ROOT, 'tools', 'triage.rb')} #{Dir.glob(File.join(out, '*/')).sort.join(' ')}`)
cases = Dir.glob(File.join(out, '*', '{' + REDUCE_TIERS.join(',') + '}', '*/')).sort
picked = cases.group_by { |d| [File.basename(File.dirname(d)), File.basename(d).sub(/-\d+\/?\z/, '')] }.values.map(&:first)
         .first(Integer(opt[:max_reduce]))
say["reducing #{picked.size} of #{cases.size} cases"]
reduced = picked.select do |d|
  system('ruby', File.join(ROOT, 'tools', 'reduce.rb'), '--spinel', spinel, d,
         out: [File.join(out, 'reduce.log'), 'a'], err: [File.join(out, 'reduce.log'), 'a'])
  File.exist?(File.join(d, 'min.rb'))
end
File.write(File.join(out, 'reduced.txt'), reduced.map { |d| d.chomp('/') }.join("\n") + "\n")
say["reduced #{reduced.size}; finished"]
