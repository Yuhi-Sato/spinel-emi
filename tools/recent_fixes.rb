# List Spinel's recent fix commits and the tests each one added, as seeds for "the fix's neighbours".
#
# A fix commit here is a non-merge commit that changes the compiler or runtime (a path outside test/ and docs/) and
# adds tests (test/*.rb). Its tests pin the shape that was fixed; mutating them (widen.rb, live.rb, ...) asks whether
# the shape is fixed along the other paths too.
#
# ruby tools/recent_fixes.rb --repo SPINEL_GIT_CHECKOUT [--since 2026-11-01] [--max-tests 5] [--out out/recent]
#
# Writes, under --out:
#   seeds.txt   one seed per line, for `--tests @out/recent/seeds.txt`
#   fixes.tsv   commit, date, issues the message names, test, subject (one row per test)
# The seeds are the tests of the Spinel checkout that $SPINEL (or --spinel) lives in, which must contain the commits;
# --repo is only read for its history. A commit adding more than --max-tests tests (a bulk import) is skipped.
require 'fileutils'
require_relative '../lib/harness'

opt = { repo: nil, since: '2026-11-01', max_tests: 5, out: 'out/recent', spinel: nil }
args = ARGV.dup
until args.empty?
  k = args.shift.delete_prefix('--').tr('-', '_').to_sym
  abort "unknown option --#{k}" unless opt.key?(k)
  opt[k] = k == :max_tests ? Integer(args.shift) : args.shift
end
abort 'pass --repo SPINEL_GIT_CHECKOUT' unless opt[:repo]
spinel = opt[:spinel] || EMI.default_spinel or abort 'spinel not found: pass --spinel PATH or set SPINEL'
test_dir = File.dirname(EMI.default_tests(spinel))

def git(repo, *args)
  out, err, st = Open3.capture3('git', '-C', repo, *args)
  abort "git #{args.first}: #{err}" unless st.success?
  out
end

# hash => issues named in the message
issues = git(opt[:repo], 'log', '--no-merges', "--since=#{opt[:since]}", '--format=%H%x1f%B%x1e').split("\x1e")
         .to_h { |c| h, b = c.strip.split("\x1f", 2); [h, b.to_s.scan(/#\d{3,}/).uniq] }

rows = []
cur = nil
log = git(opt[:repo], 'log', '--no-merges', "--since=#{opt[:since]}", '--date=short', '--name-status',
          '--format=@@%H%x09%ad%x09%s')
(log.lines.map(&:chomp) + ['@@']).each do |l|
  if l.start_with?('@@')
    if cur && cur[:impl] && cur[:tests].any? && cur[:tests].size <= opt[:max_tests]
      cur[:tests].each { |t| rows << [cur[:hash][0, 10], cur[:date], issues[cur[:hash]].to_a.join(','), t, cur[:subject]] }
    end
    h, d, s = l.delete_prefix('@@').split("\t", 3)
    cur = { hash: h, date: d, subject: s, impl: false, tests: [] }
  elsif (m = l.match(/\A(\w)\d*\t(?:\S+\t)?(\S+)\z/))
    st, path = m[1], m[2]
    if path.match?(%r{\Atest/[^/]+\.rb\z})
      cur[:tests] << File.basename(path) if st == 'A'
    elsif !path.start_with?('test/', 'docs/') && !path.end_with?('.md')
      cur[:impl] = true
    end
  end
end

# Keep the tests the seed checkout has (with an expected output); a later commit may have renamed or removed one.
rows.select! { |r| File.exist?(File.join(test_dir, "#{r[3]}.expected")) }
FileUtils.mkdir_p(opt[:out])
File.write(File.join(opt[:out], 'seeds.txt'), rows.map { |r| File.join(test_dir, r[3]) }.uniq.join("\n") + "\n")
File.write(File.join(opt[:out], 'fixes.tsv'), rows.map { |r| r.join("\t") }.join("\n") + "\n")
puts "#{rows.map(&:first).uniq.size} fix commits, #{rows.map { |r| r[3] }.uniq.size} seeds in #{opt[:out]}"
