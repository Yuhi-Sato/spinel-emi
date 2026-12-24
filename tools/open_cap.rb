# The night's cap on the account's open issues on matz/spinel (all of them together), raised while upstream keeps up.
#
# ruby tools/open_cap.rb [--issues FILE.json] [--now "YYYY-MM-DD HH:MM"] [--out DIR]
#
# Decided once a night: the first run appends a line to OUT/cap.tsv and prints it, later runs that night print the same
# line. The cap goes up by STEP when all of these hold, and otherwise stays (it is never lowered here):
#   - in the last 24 hours at least one issue was closed as completed, and no fewer than were opened;
#   - the open issues are at most half the cap;
#   - the new cap is at most two days of closing at the average of the last 7 days.
# --issues reads the issues from a file (for tests) in place of `gh`.
require 'fileutils'
require 'json'
require 'open3'
require 'time'

STEP = 20
START = 100
COLUMNS = %w[night closed_24h opened_24h open avg_closed_7d cap reason].freeze

opt = { issues: nil, now: nil, out: File.expand_path('../out/nightly', __dir__) }
args = ARGV.dup
until args.empty?
  key = args.shift.delete_prefix('--').to_sym
  abort 'usage: ruby tools/open_cap.rb [--issues FILE] [--now TIME] [--out DIR]' unless opt.key?(key) && !args.empty?
  opt[key] = args.shift
end
now = opt[:now] ? Time.parse(opt[:now]) : Time.now
night = (now - 12 * 3600).strftime('%Y-%m-%d')
file = File.join(opt[:out], 'cap.tsv')
rows = File.exist?(file) ? File.readlines(file, chomp: true).drop(1).map { |l| COLUMNS.zip(l.split("\t")).to_h } : []
show = ->(row) { puts(COLUMNS.map { |c| "#{c}=#{row[c]}" }.join("\n")) }
if (row = rows.reverse.find { |r| r['night'] == night })
  show[row]
  exit
end

if opt[:issues]
  json = File.read(opt[:issues])
else
  json, err, st = Open3.capture3('gh', 'issue', 'list', '-R', 'matz/spinel', '--author', '@me', '--state', 'all',
                                 '--limit', '10000', '--json', 'number,createdAt,closedAt,stateReason')
  abort "gh failed, cap not decided: #{err}" unless st.success?
end
issues = JSON.parse(json)
opened = issues.map { |i| Time.parse(i['createdAt']) }
closed = issues.select { |i| i['closedAt'] && i['stateReason'] == 'COMPLETED' }.map { |i| Time.parse(i['closedAt']) }
within = ->(times, days) { times.count { |t| t <= now && t > now - days * 86_400 } }
closed24 = within[closed, 1]
opened24 = within[opened, 1]
open_now = issues.count { |i| i['closedAt'].nil? }
average = (within[closed, 7] / 7.0).round(1)
cap = rows.empty? ? START : Integer(rows.last['cap'])

why = if closed24.zero? then 'nothing closed in 24h'
      elsif closed24 < opened24 then "closed #{closed24} < opened #{opened24}"
      elsif open_now > cap / 2 then "open #{open_now} > half of #{cap}"
      elsif cap + STEP > average * 2 then "#{cap + STEP} > two days of closing (#{average}/day)"
      end
row = { 'night' => night, 'closed_24h' => closed24, 'opened_24h' => opened24, 'open' => open_now,
        'avg_closed_7d' => average, 'cap' => why ? cap : cap + STEP,
        'reason' => why ? "kept: #{why}" : "raised from #{cap}: upstream keeps up" }
FileUtils.mkdir_p(opt[:out])
File.write(file, "#{COLUMNS.join("\t")}\n") unless File.exist?(file)
File.write(file, "#{COLUMNS.map { |c| row[c] }.join("\t")}\n", mode: 'a')
show[row]
