# Keep the bugs reported so far with their fingerprints, and show for a new bug the known ones most like it.
#
# ruby tools/ledger.rb near --ledger FILE [--ledger FILE] [--repo ~/spinel] [--count 5] FINGERPRINTS.jsonl > near.md
# ruby tools/ledger.rb add --to FILE --issue NUMBER --title TITLE --fingerprints FINGERPRINTS.jsonl CASE
#
# A ledger has one JSON object per line: the issue, its title, its program, the commit that mended it if known, if it is closed, and the
# tier, message and marks of tools/fingerprint.rb. ledger/known.jsonl is the one of this repository; `add` writes to
# another, so that a run changes no tracked file. A FILE of `near` that does not exist is an empty ledger.
#
# `near` writes, for each new bug, its program, the other new bugs most like it, the open known ones and the closed ones,
# each with the marks the pair shares and its program. The open ones come first, and apart, since a new bug of their cause
# is not to be reported again, and among fewer bugs the nearest are right more often. Issues one commit mended are one cause: only the likest is shown, with the numbers of
# the rest. --repo is a Spinel checkout whose log (`Fixes #1`) tells of commits later than the ledger.
#
# It is a list to read, not an answer. Nearness alone does not make one cause: compare the programs.
require_relative 'group'

module EMI
  module Ledger
    module_function

    def read(file) = File.exist?(file) ? File.readlines(file, encoding: 'UTF-8').map { |line| JSON.parse(line) } : []

    # What a ledger keeps of a fingerprint. The C differences count for nothing (Group::WEIGHTS) and are long.
    def entry(print_of, issue:, title:, program:, fix: nil, closed: false)
      { 'issue' => issue, 'title' => title, 'fix' => fix, 'closed' => closed, 'tier' => print_of['tier'], 'size' => program.bytesize,
        'program' => program, 'marks' => print_of['marks'].except('code') }
    end

    # {issue number => the last commit whose message says it fixes the issue}
    def fixes(repo)
      log = IO.popen(['git', '-C', repo, 'log', '--no-merges', '--reverse', '--since=2026-10-01', '--format=%h%x1f%B%x1e'], encoding: 'UTF-8', &:read)
      log.scrub.split("\x1e").each_with_object({}) do |commit, found|
        sha, message = commit.strip.split("\x1f", 2)
        message.to_s.scan(/\b(?:fix(?:e[sd])?|close[sd]?|resolve[sd]?):?\s+((?:[,\s]|and|#\d+)+)/i) { |(list)| list.scan(/#(\d+)/) { |(n)| found[n.to_i] = sha } }
      end
    end

    def open?(bug) = !bug['fix'] && !bug['closed']

    # [[new bug, [other new bugs], [open known bugs], [closed ones]]...], the likest first. A bug is [index in fresh +
    # known, likeness, shared marks], and a known one has the other issues of its cause after them.
    def near(fresh, known, count: 5)
      group = Group.new(fresh + known)
      causes = known.group_by { |k| k['fix'] || k['issue'] }
      fresh.each_index.map do |i|
        ranked = ((0...fresh.size + known.size).to_a - [i]).sort_by { |j| [-group.likeness(i, j), j] }
        new_ones, old_ones = ranked.partition { |j| j < fresh.size }
        cause = ->(j) { known[j - fresh.size].then { |k| k['fix'] || k['issue'] } }
        pick = ->(j) { [j, group.likeness(i, j), group.reasons([i, j], 5).map { |r| r.sub(/ \(2\/2\)\z/, '') }] }
        with_rest = ->(j) { [*pick[j], causes[cause[j]].map { |k| k['issue'] } - [known[j - fresh.size]['issue']]] }
        [i, new_ones.first(3).map(&pick), *old_ones.uniq(&cause).partition { |j| open?(known[j - fresh.size]) }.map { |js| js.first(count).map(&with_rest) }]
      end
    end

    def program_of(path) = File.directory?(path) ? %w[min.rb mutant.rb].map { |f| File.join(path, f) }.find { |f| File.exist?(f) } : path

    def message(bug) = bug['marks']['error'].find { |m| m.start_with?('message ') }&.delete_prefix('message ')

    def describe(bug) = [bug['tier'], message(bug)].compact.join(': ')

    def fenced(program) = "```ruby\n#{program.chomp}\n```\n"

    def known_text(bug, place, like, why, rest)
      text = format("\n### %s: #%d, likeness %.2f\n\n%s\n\n", place, bug['issue'], like, bug['title'])
      text << "- #{bug['fix'] ? "mended by #{bug['fix'][0, 10]}" : 'no commit says it mends it'}"
      text << ", with #{rest.first(8).map { |r| "##{r}" }.join(', ')}#{' and more' if rest.size > 8}" unless rest.empty?
      text << "\n- #{describe(bug)}\n- shared: #{why.join('; ')}\n\n#{fenced(bug['program'])}"
    end

    def report(fresh, known, count: 5)
      near(fresh, known, count: count).map { |i, new_ones, *old_ones|
        text = +"## #{fresh[i]['case']}\n\n#{describe(fresh[i])}\n\n#{fenced(File.read(program_of(fresh[i]['case']), encoding: 'UTF-8'))}"
        text << "\nNew bugs most like it:\n\n" unless new_ones.empty?
        new_ones.each { |j, like, why| text << format("- %.2f `%s` (%s)\n", like, fresh[j]['case'], why.join('; ')) }
        %w[open closed].zip(old_ones).each do |state, list|
          list.each_with_index { |(j, like, why, rest), n| text << known_text(known[j - fresh.size], "#{state} #{n + 1}", like, why, rest) }
        end
        text
      }.join("\n")
    end
  end
end

if $PROGRAM_NAME == __FILE__
  usage = 'usage: ruby tools/ledger.rb near --ledger FILE... [--repo DIR] [--count N] FINGERPRINTS.jsonl | ' \
          'add --to FILE --issue N --title TITLE --fingerprints FILE CASE'
  args = ARGV.dup
  take = ->(name) { (i = args.index(name)) && (args[i + 1] or abort usage) && args.slice!(i, 2).last }
  case args.shift
  when 'near'
    ledgers = []
    while (file = take['--ledger']) do ledgers << file end
    repo, count = take['--repo'], Integer(take['--count'] || 5)
    abort usage if ledgers.empty? || args.size != 1
    known = ledgers.flat_map { |f| EMI::Ledger.read(f) }.to_h { |bug| [bug['issue'], bug] }.values
    fixes = repo ? EMI::Ledger.fixes(repo) : {}
    known.each { |bug| bug['fix'] ||= fixes[bug['issue']] }
    puts EMI::Ledger.report(EMI::Ledger.read(args.first), known, count: count)
  when 'add'
    to, issue, title, prints = %w[--to --issue --title --fingerprints].map(&take)
    abort usage unless to && issue && title && prints && args.size == 1
    wanted = File.expand_path(args.first)
    bug = EMI::Ledger.read(prints).find { |p| File.expand_path(p['case']) == wanted } or abort "no fingerprint of #{args.first} in #{prints}"
    entry = EMI::Ledger.entry(bug, issue: Integer(issue), title: title, program: File.read(EMI::Ledger.program_of(wanted), encoding: 'UTF-8'))
    File.open(to, 'a') { |f| f.puts JSON.generate(entry) }
  else abort usage
  end
end
