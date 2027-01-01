# How often the ledger shows a bug's partner: ruby results/2027-01-01-cause-groups/ledger_score.rb
#
# Asks for each issue of ledger/known.jsonl whose fix commit closed another too: how many causes are nearer than one the
# same commit mended? `all` ranks the whole ledger, `open` only the issues that were open when it was filed (dates.tsv),
# for those whose partner was one of them.
require_relative '../../tools/ledger'

BUGS = EMI::Ledger.read(File.expand_path('../../ledger/known.jsonl', __dir__))
DATES = File.readlines(File.join(__dir__, 'dates.tsv'), chomp: true).drop(1).to_h { |l| l.split("\t").then { |n, from, to| [n.to_i, [from, to || '9']] } }
GROUP = EMI::Group.new(BUGS)
cause = ->(i) { BUGS[i]['fix'] || BUGS[i]['issue'] }
paired = BUGS.each_index.select { |i| BUGS[i]['fix'] }.group_by(&cause).values.select { |v| v.size > 1 }.flatten
place = lambda do |i, pool|
  pool.sort_by { |j| [-GROUP.likeness(i, j), j] }.uniq(&cause).index { |j| cause[j] == cause[i] }&.succ
end
was_open = lambda do |i|
  filed = DATES[BUGS[i]['issue']].first
  BUGS.each_index.select { |j| j != i && DATES[BUGS[j]['issue']].then { |from, to| from <= filed && to > filed } }
end
{ 'all' => paired.map { |i| place[i, BUGS.each_index.to_a - [i]] }, 'open' => paired.filter_map { |i| place[i, was_open[i]] } }.each do |name, places|
  puts "#{name}: #{places.size} issues; partner nearest #{places.count(1)}, in five #{places.count { |n| n <= 5 }}, in ten #{places.count { |n| n <= 10 }}"
end
pools = paired.map { |i| was_open[i].size }.sort
puts "#{BUGS.size} bugs in the ledger, #{pools[pools.size / 2]} open when one was filed (median)"
