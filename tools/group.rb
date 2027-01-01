# Group bugs that look like one cause, from the fingerprints of tools/fingerprint.rb, and say why.
#
# ruby tools/group.rb [--at 0.35] FINGERPRINTS.jsonl...
# ruby tools/group.rb --near 5 FINGERPRINTS.jsonl...
#
# With --near, prints for each bug the bugs most like it and the marks each pair shares: the list to check by hand. It
# is the use to prefer: for most bugs with a partner of one cause the five nearest hold one, while the groups
# alone mix causes and split them (results/2027-01-01-cause-groups).
#
# Two bugs are alike by the marks they share, a rare mark counting more than a common one (its weight is the log of how
# few of the bugs have it). Each of the five sets of marks gives a number from 0 to 1, and their mean by WEIGHTS is the
# likeness. The closest two groups are merged, by the mean likeness of their pairs, until none is at least --at.
# A group is a guess to be checked with a fix: what one fix mends is one cause.
#
# Prints the groups, the largest first, each with its smallest program first and the marks most of it shares.
require 'json'
require 'set'

module EMI
  class Group
    # The C counts for nothing: with it the partners of fewer bugs were found (results/2027-01-01-cause-groups).
    WEIGHTS = { 'error' => 1.0, 'cure' => 1.0, 'code' => 0.0, 'sense' => 1.0, 'shape' => 1.0 }.freeze

    # Marks of the lines that only show a result (`p`, `rescue => e` with `puts e.message`), in most programs whatever
    # their bug. They find no fewer partners without them, and the reasons read better.
    SHOWS = /ErrorHighlight|#message|(?:^| )(?:message|rescue|begin|p|puts|top)(?: |$)/

    def initialize(prints, weights: WEIGHTS)
      @prints = prints
      @weights = weights.select { |_, w| w.positive? }
      @marks = prints.map { |p| @weights.keys.to_h { |kind| [kind, p['marks'].fetch(kind, []).reject { |m| %w[sense shape].include?(kind) && m.match?(SHOWS) }.to_set] } }
      @rarity = @weights.keys.to_h do |kind|
        seen = @marks.flat_map { |m| m[kind].to_a }.tally
        [kind, seen.transform_values { |n| Math.log((prints.size + 1.0) / n) }]
      end
      @like = {}
    end

    def likeness(i, j)
      @like[i < j ? [i, j] : [j, i]] ||= begin
        sum = total = 0.0
        @weights.each do |kind, weight|
          a, b = @marks[i][kind], @marks[j][kind]
          # Neither has a mark of the set (no edit cured them): it tells nothing. One has: they differ in it.
          next if a.empty? && b.empty?
          sum += weight * weigh(kind, a & b) / weigh(kind, a | b)
          total += weight
        end
        total.zero? ? 0.0 : sum / total
      end
    end

    # The `count` bugs most like bug i, the likest first.
    def near(i, count = 5) = (@prints.each_index.to_a - [i]).max_by(count) { |j| [likeness(i, j), -j] }

    # [[index...]...]
    def groups(at)
      merges.take_while { |like, _, _| like >= at }
            .each_with_object(@prints.each_index.to_h { |i| [i, [i]] }) { |(_, a, b), all| all[a] += all.delete(b) }.values
    end

    # Every merge down to one group, [likeness, kept, merged into it]; average linkage never rises, so a cut is a prefix.
    def merges
      @merges ||= begin
        size = @prints.each_index.to_h { |i| [i, 1] }
        like = {}
        @prints.each_index { |i| (i + 1...@prints.size).each { |j| like[[i, j]] = likeness(i, j) } }
        found = []
        until like.empty?
          (a, b), best = like.max_by { |pair, value| [value, -pair[0], -pair[1]] }
          found << [best, a, b]
          size.each_key do |c|
            next if c == a || c == b
            one, two = [a, c].sort, [b, c].sort
            like[one] = (like[one] * size[a] + like.delete(two) * size[b]) / (size[a] + size[b])
          end
          like.delete([a, b])
          size[a] += size.delete(b)
        end
        found
      end
    end

    # The marks at least two thirds of the group has, the rarest first.
    def reasons(group, count = 6)
      @weights.keys.flat_map { |kind|
        group.flat_map { |i| @marks[i][kind].to_a }.tally.select { |_, n| n * 3 >= group.size * 2 }
             .map { |mark, n| [@rarity[kind][mark], "#{kind}: #{mark} (#{n}/#{group.size})"] }
      }.max_by(count, &:first).map(&:last)
    end

    private

    def weigh(kind, marks) = marks.sum(0.0) { |m| @rarity[kind][m] }.then { |w| w.zero? ? 1e-9 : w }
  end
end

if $PROGRAM_NAME == __FILE__
  args = ARGV.dup
  at = (i = args.index('--at')) ? Float(args.slice!(i, 2).last) : 0.35
  near = (i = args.index('--near')) && Integer(args.slice!(i, 2).last)
  abort 'usage: ruby tools/group.rb [--at LIKENESS | --near COUNT] FINGERPRINTS.jsonl...' if args.empty?
  prints = args.flat_map { |f| File.readlines(f).map { |line| JSON.parse(line) } }
  grouping = EMI::Group.new(prints)
  if near
    prints.each_index do |i|
      puts "#{prints[i]['size']}B\t#{prints[i]['case']}"
      grouping.near(i, near).each { |j| puts format("  %.2f\t%s\t%s", grouping.likeness(i, j), prints[j]['case'], grouping.reasons([i, j], 4).map { |r| r.sub(/ \(2\/2\)\z/, '') }.join('; ')) }
    end
    exit
  end
  grouping.groups(at).sort_by { |g| [-g.size, g.min] }.each_with_index do |group, n|
    puts "group #{n + 1}: #{group.size}"
    grouping.reasons(group).each { |reason| puts "  #{reason}" } if group.size > 1
    group.sort_by { |i| prints[i]['size'] }.each { |i| puts "  #{prints[i]['size']}B\t#{prints[i]['case']}" }
  end
end
