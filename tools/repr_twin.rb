# Asks of each finding of a builtin_row_probe run whether its representation form is what makes it differ.
#
# ruby tools/repr_twin.rb SPINEL_ROOT PROBE_OUT OPS_RE --out DIR [--jobs J] [--pick RE]
#
# SPINEL_ROOT, PROBE_OUT and OPS_RE as for repr_split.rb. For each wrong or refused case whose receiver is the sample
# read out of a mixed Array, through `k == 0 ? v : nil` or through an RBS `T?` identity, or whose receiver is typed and
# an argument is read out of a mixed Array, the tool makes its twin: the same levels with the receiver a typed local
# and each argument read out of a mixed Array given directly (boxed -> typed, boxed_wrong -> wrong). It runs the case
# and the twin each alone, under CRuby and Spinel, as the probe's own confirmation does, and calls the case
#   form        it differs alone and its twin agrees with CRuby: the representation is what makes it differ
#   typed too   it differs alone and so does its twin
#   not alone   it agrees with CRuby when run alone (the run took a difference beside other cases as its own)
# An all-typed finding is run alone only (typed, or not alone). Cases whose receiver is nil or another class are left
# out (repr_split.rb's nil/other). --pick keeps the cases of the ops matching RE (OPS_RE must stay the run's, since
# it numbers the cases). Writes DIR/twins.tsv, one line per case, and prints the totals.
Encoding.default_external = 'UTF-8'
require 'fileutils'

root, out, ops_re, *rest = ARGV
usage = 'usage: ruby tools/repr_twin.rb SPINEL_ROOT PROBE_OUT OPS_RE --out DIR [--jobs J] [--pick RE]'
dir = nil
jobs = 4
pick = nil
until rest.empty?
  case rest.shift
  when '--out' then dir = File.expand_path(rest.shift.to_s)
  when '--jobs' then jobs = Integer(rest.shift)
  when '--pick' then pick = Regexp.new(rest.shift.to_s)
  else abort usage
  end
end
abort usage unless ops_re && dir

root = File.expand_path(root)
require File.join(root, 'tools', 'builtin_row_gen.rb')
gen = BuiltinRowGen
WRONG = ProbeCommon::WRONG
# tools/builtin_row_probe.rb's UNDEFINED (that file runs the probe when loaded): a name the generator defines, read
# undefined, means the program is wrong, not Spinel
UNDEFINED = Regexp.union(/NameError: undefined local variable or method '(?:brp\w*|log|r|a\d|x)'[^\n]*/,
                         /NoMethodError: undefined method '(?:brp\d+|brp_rbs_\w+|brp_norm)'[^\n]*/)
ARGS = %i[a0 a1 a2].freeze
VALUE_RECV = %w[boxed nilable rbs].freeze
TWIN_ARG = { 'boxed' => 'typed', 'boxed_wrong' => 'wrong' }.freeze

gen.choose_ops(Regexp.new(ops_re), nil)
cases = gen.covering_cases(2, 1).first
by_id = cases.to_h { |c| [c.id, c] }

tier = {}
Dir.glob(File.join(out, '{' + ProbeCommon::LABELS.join(',') + '}', '{,absorbed/}*.rb')).each do |f|
  label, id = File.foreach(f).first.match(/\A# ([\w-]+): case (\d+):/)&.captures
  tier[id.to_i] = WRONG.include?(label) ? 'wrong' : 'refused' if id
end

def form(r)
  if r[:recv] == 'typed'
    ARGS.any? { |a| r[a].to_s.start_with?('boxed') } ? 'boxed arg' : 'all typed'
  else
    VALUE_RECV.include?(r[:recv]) ? 'value recv' : 'nil/other'
  end
end

todo = tier.keys.sort.filter_map do |id|
  c = by_id[id] or next
  next if pick && !c.realized[:op].match?(pick)

  fm = form(c.realized)
  next if fm == 'nil/other'

  twin = nil
  if fm != 'all typed'
    row = c.realized.dup
    row[:recv] = 'typed' if VALUE_RECV.include?(row[:recv])
    ARGS.each { |a| row[a] = TWIN_ARG.fetch(row[a], row[a]) if row.key?(a) }
    t = gen.render(1_000_000 + id, row)
    twin = t if t.realized == row
  end
  [c, fm, twin]
end

FileUtils.mkdir_p(dir)
work = File.join(dir, 'work')
FileUtils.mkdir_p(work)
ENV['TMPDIR'] = work
spinel = File.join(root, 'spinel')
probe = ProbeCommon::Probe.new(gen, spinel, RbConfig.ruby, 30, work, [], UNDEFINED, false, true)

queue = Queue.new
todo.each { |t| queue << t }
queue.close
rows = []
lock = Mutex.new
threads = Array.new(jobs) do
  probe.start do
    while (item = queue.pop)
      c, fm, twin = item
      orig = probe.judge_alone(c)
      tw = twin && orig[0] != 'ran' ? probe.judge_alone(twin) : nil
      verdict = if orig[0] == 'ran' then 'not alone'
                elsif fm == 'all typed' then 'typed'
                elsif twin.nil? then 'no twin'
                elsif tw[0] == 'ran' then 'form'
                else 'typed too'
                end
      r = c.realized
      lock.synchronize do
        rows << [r[:op], c.id, tier[c.id], fm, r[:recv], ARGS.map { |a| r[a] || '-' }.join(','), orig[0], orig[1],
                 tw ? tw[0] : '-', tw ? tw[1] : '-', verdict]
      end
    end
  end
end
probe.finish(threads)

rows.sort_by! { |row| row[1] }
File.open(File.join(dir, 'twins.tsv'), 'w') do |io|
  io.puts %w[op case tier form recv args label kind twin_label twin_kind verdict].join("\t")
  rows.each { |row| io.puts row.join("\t") }
end
FileUtils.rm_rf(work)

%w[wrong refused].each do |t|
  mine = rows.select { |row| row[2] == t }
  puts "#{t}: #{mine.size} cases"
  mine.group_by { |row| row[3] }.sort.each do |fm, rs|
    puts "  #{fm}: " + rs.map(&:last).tally.sort_by { |_, v| -v }.map { |k, v| "#{k} #{v}" }.join(', ')
  end
  ops = mine.group_by(&:first).transform_values { |rs| rs.map(&:last) }
  per_op = ops.values.map do |vs|
    if vs.include?('typed') || vs.include?('typed too') then 'typed too'
    elsif vs.include?('form') then 'form only'
    elsif vs.include?('no twin') then 'no twin'
    else 'not alone'
    end
  end
  puts "  ops: " + per_op.tally.sort_by { |_, v| -v }.map { |k, v| "#{k} #{v}" }.join(', ')
end
