# Update and build Spinel, run mutators until a deadline, then triage and reduce the findings.
#
# The next step uses the reduced cases to write a report and file issues upstream.
#
# ruby tools/nightly.rb [--repo ~/spinel] [--until 23:00] [--jobs 6] [--limit 150] [--max-reduce 60] [--out DIR]
#
# Bugs of the boxed path (a value that may hold more than one type) are reported like any other: widen.rb is one of the
# mutators, and `--warn-widen` is not passed. The seed of each run is the date, so a night can be run again.
#
# A run started before noon belongs to the night before (its date names OUT and the seed). A night is run once: when
# its nightly.log exists, or ~/spinel is not on master with no tracked changes, nothing is started. When --until has
# passed or is more than 8 hours away (a late start), the run takes 3 hours from now instead.
#
# Temporary files go to a directory of this run, emptied after each mutator run and each reduction and removed at the
# end: a compiler killed part way leaves its spinel_split_* (hundreds of MB) behind. A start also removes what earlier
# runs left: the directories of dead runs, and spinel_split_* that nothing has written to for 12 hours.
#
# tools/cause.rb says which of the reduced cases are a refusal of a form upstream knows it does not support:
# OUT/causes.txt. tools/fingerprint.rb and tools/ledger.rb list for each of them the known bugs most like it, for the
# next step to compare: OUT/fingerprints.jsonl and OUT/near.md.
#
# Writes OUT/spinel-sha.txt, OUT/<mutator>/ (each mutator's output), OUT/triage.txt and OUT/reduced.txt (the case
# dirs whose min.rb was written, one case per seed and tier).
require 'date'
require 'fileutils'
require 'time'
require 'tmpdir'
require_relative '../lib/harness'

ROOT = EMI::ROOT
MUTATORS = [
  %w[insert --payload all --guard mix],
  %w[valuse --mode mix],
  %w[indirect --mode mix],
  %w[ignored_block --mode mix],
  %w[widen --path mix],
  %w[outline --mode mix],
  %w[blockform --mode mix],
  %w[failcall --mode mix],
  %w[scribble --mode mix],
  %w[defform --mode mix],
  %w[convert --mode mix],
  %w[sigform --mode mix],
  %w[inherit --mode mix],
  %w[decoy --mode mix],
  %w[access --mode mix],
  %w[visible --mode mix],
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

opt = { repo: File.expand_path('~/spinel'), until: '23:00', jobs: '6', out: nil, limit: '150', max_reduce: '60' }
args = ARGV.dup
until args.empty?
  k = args.shift
  key = k.delete_prefix('--').tr('-', '_').to_sym
  unless k.start_with?('--') && opt.key?(key) && !args.empty?
    abort 'usage: ruby tools/nightly.rb [--repo DIR] [--until HH:MM] [--jobs N] [--limit N] [--max-reduce N] [--out DIR]'
  end
  opt[key] = args.shift
end
abort "--until takes HH:MM, not #{opt[:until]}" unless opt[:until].match?(/\A([01]?\d|2[0-3]):[0-5]\d\z/)
started = Time.now
date = (started - 12 * 3600).strftime('%Y-%m-%d')
out = File.expand_path(opt[:out] || File.join(ROOT, 'out', 'nightly', date))
abort "already run (or running): #{out}/nightly.log exists" if File.exist?(File.join(out, 'nightly.log'))
branch = IO.popen(['git', '-C', opt[:repo], 'branch', '--show-current'], &:read).strip
changed = IO.popen(['git', '-C', opt[:repo], 'status', '--porcelain', '--untracked-files=no'], &:read).strip
abort "#{opt[:repo]} is on #{branch.inspect}, not master" unless branch == 'master'
abort "#{opt[:repo]} has tracked changes:\n#{changed}" unless changed.empty?
FileUtils.mkdir_p(out)
puts "night #{date}: #{out}"
$stdout.flush
log = File.open(File.join(out, 'nightly.log'), 'a')
say = ->(s) { log.puts("#{Time.now.strftime('%H:%M:%S')} #{s}"); log.flush }

# Temporary files (see the top).
tmp_base = Dir.tmpdir
idle = ->(d) { Dir.glob(File.join(d, '**', '*'), File::FNM_DOTMATCH).push(d).all? { |f| File.lstat(f).mtime < started - 12 * 3600 } }
stale = Dir.glob(File.join(tmp_base, 'spinel-emi-nightly-*')).select do |d|
  Process.kill(0, Integer(d[/\d+\z/])) && false
rescue Errno::ESRCH
  true
rescue StandardError
  false
end
stale += Dir.glob(File.join(tmp_base, 'spinel_split_*')).select { |d| idle[d] rescue false }
stale.select! { |d| File.directory?(d) && !File.symlink?(d) && File.owned?(d) }
stale.each { |d| FileUtils.rm_rf(d) }
say["removed #{stale.size} leftover temporary directories"]
tmp = File.join(tmp_base, "spinel-emi-nightly-#{Process.pid}")
FileUtils.mkdir_p(tmp)
main_pid = Process.pid
at_exit { FileUtils.rm_rf(tmp) if Process.pid == main_pid }
clean = -> { FileUtils.rm_rf(Dir.children(tmp).map { |f| File.join(tmp, f) }) }
ENV['TMPDIR'] = tmp

h, m = opt[:until].split(':').map(&:to_i)
deadline = Time.new(started.year, started.month, started.day, h, m)
if deadline < started - 8 * 3600 # an hour after midnight, given in the evening
  tomorrow = started.to_date + 1
  deadline = Time.new(tomorrow.year, tomorrow.month, tomorrow.day, h, m)
end
deadline = started + 3 * 3600 if deadline <= started || deadline > started + 8 * 3600
say["until #{deadline.strftime('%Y-%m-%d %H:%M')}"]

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
         '--mutants', '3', '--jobs', opt[:jobs], '--seed', (seed + i).to_s, '--out', dir]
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
    clean[]
    break
  end
  say["done #{name}: #{File.read(File.join(out, "#{name}.stdout")).lines.last.to_s.strip}"]
  clean[]
  i += 1
end

# Triage everything, then reduce one case per seed and tier, taking the mutators in turn so that --max-reduce leaves
# none of them out (stress_* are left as they are).
File.write(File.join(out, 'triage.txt'),
           `ruby #{File.join(ROOT, 'tools', 'triage.rb')} #{Dir.glob(File.join(out, '*/')).sort.join(' ')}`)
cases = Dir.glob(File.join(out, '*', '{' + REDUCE_TIERS.join(',') + '}', '*/')).sort
picked = cases.group_by { |d| [File.basename(File.dirname(d)), File.basename(d).sub(/-\d+\/?\z/, '')] }.values.map(&:first)
         .group_by { |d| File.basename(File.expand_path('../..', d)).sub(/-\d+\z/, '') }.values
         .flat_map { |ds| ds.each_with_index.map { |d, n| [n, d] } }.sort_by.with_index { |(n, _), at| [n, at] }.map(&:last)
         .first(Integer(opt[:max_reduce]))
say["reducing #{picked.size} of #{cases.size} cases"]
reduced = picked.select do |d|
  system('ruby', File.join(ROOT, 'tools', 'reduce.rb'), '--spinel', spinel, d,
         out: [File.join(out, 'reduce.log'), 'a'], err: [File.join(out, 'reduce.log'), 'a'])
  clean[]
  File.exist?(File.join(d, 'min.rb'))
end
File.write(File.join(out, 'reduced.txt'), reduced.map { |d| d.chomp('/') }.join("\n") + "\n")
unless reduced.empty?
  causes = IO.popen(['ruby', File.join(ROOT, 'tools', 'cause.rb'), *reduced], &:read)
  File.write(File.join(out, 'causes.txt'), causes)
  say["causes: #{causes.lines.count { |l| l.start_with?('hold') }} to hold back, #{causes.lines.count { |l| l.start_with?('file') }} of none of them"]
  prints = File.join(out, 'fingerprints.jsonl')
  system('ruby', File.join(ROOT, 'tools', 'fingerprint.rb'), '--spinel', spinel, *reduced.map { |d| d.chomp('/') },
         out: prints, err: [File.join(out, 'fingerprint.log'), 'a'])
  clean[]
  # the bugs filed since the ledger of the repository was made are in the one next to filed.tsv
  system('ruby', File.join(ROOT, 'tools', 'ledger.rb'), 'near', '--ledger', File.join(ROOT, 'ledger', 'known.jsonl'),
         '--ledger', File.join(ROOT, 'out', 'nightly', 'ledger.jsonl'), '--repo', opt[:repo], prints,
         out: File.join(out, 'near.md'), err: [File.join(out, 'fingerprint.log'), 'a'])
  say["near: #{File.readlines(prints).size} of #{reduced.size} cases compared with the ledger"]
end
say["reduced #{reduced.size}; finished"]
