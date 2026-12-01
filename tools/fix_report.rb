# Per fix commit: were the neighbours of the fix fixed too?
#
# ruby tools/fix_report.rb out/recent/fixes.tsv OUT [more OUT dirs]
#
# Reads the fixes.tsv of recent_fixes.rb and, in each OUT of a run seeded with its seeds.txt, seeds.tsv (what happened
# to each seed) and the case dirs. A fix counts as tested when one of its tests gave a kept mutant (CRuby printed the
# same), and as incomplete when one of those mutants is a case (wrong, build, crash, timeout). Prints one line per
# incomplete fix, then the totals.
#
# A case reduced by reduce.rb has a min.rb; cases with the same min.rb count once in "distinct".
Encoding.default_external = 'UTF-8'
CASE_TIERS = %w[wrong build crash timeout compile_timeout stress_crash stress_wrong].freeze
KEPT = CASE_TIERS + %w[ok refused stress_timeout]

fixes_tsv, *outs = ARGV
abort 'usage: ruby tools/fix_report.rb FIXES_TSV OUT...' if outs.empty?

fixes = Hash.new { |h, k| h[k] = { tests: [] } } # commit => { date:, issues:, subject:, tests: }
File.readlines(fixes_tsv, chomp: true).each do |l|
  c, date, issues, test, subject = l.split("\t", 5)
  fixes[c].merge!(date: date, issues: issues, subject: subject)
  fixes[c][:tests] << File.basename(test, '.rb')
end

kept = Hash.new(0) # seed basename => kept mutants
cases = Hash.new { |h, k| h[k] = [] } # seed basename => [[tier, dir]]
outs.each do |out|
  File.foreach(File.join(out, 'seeds.tsv'), chomp: true) do |l|
    path, counts = l.split("\t", 2)
    counts.to_s.scan(/(\w+)=(\d+)/) { |k, v| kept[File.basename(path, '.rb')] += v.to_i if KEPT.include?(k) }
  end
  CASE_TIERS.each do |tier|
    Dir.glob(File.join(out, tier, '*/')).each do |d|
      cases[File.basename(d).sub(/-\d+\z/, '')] << [tier, d]
    end
  end
end

tested = fixes.select { |_, f| f[:tests].any? { |t| kept[t] > 0 } }
incomplete = tested.select { |_, f| f[:tests].any? { |t| cases[t].any? } }
incomplete.sort_by { |_, f| f[:date] }.each do |c, f|
  cs = f[:tests].flat_map { |t| cases[t] }
  tiers = cs.map(&:first).tally.map { |k, v| "#{k}=#{v}" }.join(' ')
  mins = cs.filter_map { |_, d| m = File.join(d, 'min.rb'); File.read(m) if File.exist?(m) }.uniq.size
  puts [c, f[:date], f[:issues].to_s.empty? ? '-' : f[:issues], tiers, mins > 0 ? "distinct=#{mins}" : '',
        f[:subject]].join("\t")
  cs.each { |_, d| puts "\t#{d}" }
end
pct = tested.empty? ? 0 : (100.0 * incomplete.size / tested.size).round(1)
puts "#{fixes.size} fixes, #{tested.size} tested, #{incomplete.size} with a neighbour that differs (#{pct}%)"
