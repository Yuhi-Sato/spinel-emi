# Score tools/group.rb against the fix commits: ruby results/2027-01-01-cause-groups/score.rb
#
# truth.tsv      issue, cause (the commit that mended it), tier just before the commit
# fingerprints.jsonl  tools/fingerprint.rb on each issue's program, with the Spinel just before its fix; give
#                     one-version.jsonl as the argument for the same with one Spinel (8570aa47a) for all
#
# A pair of issues is right when it is together in both or apart in both. `mixed` counts pairs put together that two
# commits mended, `split` pairs put apart that one commit mended.
require_relative '../../tools/group'

TRUTH = File.readlines(File.join(__dir__, 'truth.tsv'), chomp: true).drop(1).to_h { |l| l.split("\t").first(2) }
FILE = ARGV[0] || File.join(__dir__, 'fingerprints.jsonl')
ALL = File.readlines(FILE).map { |l| JSON.parse(l) }.select { |p| TRUTH[p['case']] }
CUTS = (4..80).map { |n| n / 100.0 }

def score(prints, groups)
  cause = prints.map { |p| TRUTH[p['case']] }
  group = {}
  groups.each_with_index { |g, n| g.each { |i| group[i] = n } }
  together = mixed = split = 0
  prints.each_index.to_a.combination(2) do |i, j|
    same, put = cause[i] == cause[j], group[i] == group[j]
    together += 1 if same && put
    mixed += 1 if !same && put
    split += 1 if same && !put
  end
  f = together.zero? ? 0.0 : 2.0 * together / (2 * together + mixed + split)
  { f: f, together: together, mixed: mixed, split: split, groups: groups.size }
end

def show(name, s, at) = puts(format('%-28s at %.2f  F %.2f  together %3d  mixed %3d  split %3d  groups %3d', name, at, s[:f], s[:together], s[:mixed], s[:split], s[:groups]))

def best(prints, weights)
  g = EMI::Group.new(prints, weights: weights)
  CUTS.map { |at| [score(prints, g.groups(at)), at] }.max_by { |s, at| [s[:f], at] }
end

# The cut chosen on the causes of four fifths, used on the fifth, five times: how it does on causes not seen.
def unseen(weights)
  folds = TRUTH.values.uniq.shuffle(random: Random.new(1)).each_with_index.to_h { |c, i| [c, i % 5] }
  sum = Hash.new(0)
  5.times do |k|
    test, train = ALL.partition { |p| folds[TRUTH[p['case']]] == k }
    _, at = best(train, weights)
    score(test, EMI::Group.new(test, weights: weights).groups(at)).each { |key, v| sum[key] += v }
  end
  sum[:f] = 2.0 * sum[:together] / (2 * sum[:together] + sum[:mixed] + sum[:split])
  sum
end

# Of the issues with a partner of one cause: [how many, with a partner nearest, with one in the nearest five].
def partners(weights)
  group = EMI::Group.new(ALL, weights: weights)
  cause = ALL.map { |p| TRUTH[p['case']] }
  paired = ALL.each_index.select { |i| cause.count(cause[i]) > 1 }
  found = [1, 5].map { |n| paired.select { |i| group.near(i, n).any? { |j| cause[j] == cause[i] } } }
  # without the cause of ten, whose issues find a partner most easily
  big = cause.tally.max_by(&:last).first
  [paired.size, *found.map(&:size), paired.count { |i| cause[i] != big }, found.last.count { |i| cause[i] != big }]
end

# The same for five issues drawn at random.
def chance
  sizes = ALL.map { |p| TRUTH[p['case']] }.tally.values
  others = ALL.size - 1
  sizes.select { |n| n > 1 }.sum { |n| n * (1 - (0...5).inject(1.0) { |miss, k| miss * (others - (n - 1) - k) / (others - k) }) }
end

if $PROGRAM_NAME == __FILE__
  kinds = EMI::Group::WEIGHTS.keys
  puts "#{ALL.size} issues, #{ALL.map { |p| TRUTH[p['case']] }.uniq.size} causes, #{ALL.group_by { |p| TRUTH[p['case']] }.values.sum { |v| v.size * (v.size - 1) / 2 }} pairs of one cause, #{ALL.count { |p| p['cures'].empty? }} issues without a cure"
  sets = kinds.map { |k| [k] } + [%w[error code shape], kinds - ['code'], kinds]
  puts format('a partner among the nearest (five at random: %.1f):', chance)
  sets.each { |set| puts format('%-30s of %d: nearest %d, five nearest %d; without the cause of ten, of %d: %d', set.join('+'), *partners(set.to_h { |k| [k, 1.0] })) }
  puts 'groups, best cut (chosen on the same issues, so an upper bound):'
  sets.each { |set| s, at = best(ALL, set.to_h { |k| [k, 1.0] }); show(set.join('+'), s, at) }
  puts 'groups, cut chosen on other causes:'
  sets.each { |set| show(set.join('+'), unseen(set.to_h { |k| [k, 1.0] }), 0) }
end
