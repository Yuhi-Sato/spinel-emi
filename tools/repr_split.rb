# Splits the findings of a builtin_row_probe run by the representation of the receiver and the arguments.
#
# ruby tools/repr_split.rb SPINEL_ROOT PROBE_OUT OPS_RE [--tsv FILE]
#
# SPINEL_ROOT is the Spinel tree whose `tools/builtin_row_probe.rb` wrote PROBE_OUT, run as
# `--ops OPS_RE --no-reduce` with the default strength and seed (its cases are made again here from the same
# generator, so their ids match the ids in the findings; the CRuby baselines it cached are read, not made again).
#
# A case falls in one of four forms:
#   all typed     the receiver is a typed local and no argument is read out of a mixed Array
#   boxed arg     the receiver is typed and an argument is read out of a mixed Array
#   value recv    the receiver is the sample, read out of a mixed Array, through `k == 0 ? v : nil` or through an RBS
#                 `T?` identity
#   nil/other     the receiver is nil or a value of another class (the call must raise NoMethodError): it tests the
#                 dispatch on a boxed value, not the method
# Prints, for the wrong answers and for the refusals: the cases by form and by receiver, and the ops by whether they
# go wrong with every value typed ("typed too"), only in boxed arg or value recv cases ("form only"), or neither. An op
# counted "form only" may still go wrong typed in a case the covering array did not make. --tsv writes one line per op.
Encoding.default_external = 'UTF-8'

root, out, ops_re, *rest = ARGV
abort 'usage: ruby tools/repr_split.rb SPINEL_ROOT PROBE_OUT OPS_RE [--tsv FILE]' unless ops_re
tsv = rest[0] == '--tsv' ? rest[1] : nil

require File.join(File.expand_path(root), 'tools', 'builtin_row_gen.rb')
WRONG = ProbeCommon::WRONG
REFUSED = ProbeCommon::LABELS - WRONG

BuiltinRowGen.choose_ops(Regexp.new(ops_re), nil)
cases = BuiltinRowGen.covering_cases(2, 1).first
by_id = cases.to_h { |c| [c.id, c] }

# case id => tier ('wrong', 'refused' or 'documented') of its finding
tier = {}
interactions = 0
Dir.glob(File.join(out, '{' + ProbeCommon::LABELS.join(',') + '}', '{,absorbed/}*.rb')).each do |f|
  head = File.foreach(f).take_while { |l| l.start_with?('#') }
  label, id = head[0].match(/\A# ([\w-]+): case (\d+):/)&.captures
  next interactions += 1 unless id
  tier[id.to_i] = if head.any? { |l| l.start_with?('# documented:') } then 'documented'
                  elsif WRONG.include?(label) then 'wrong'
                  else 'refused'
                  end
end

ARGS = %i[a0 a1 a2].freeze
VALUE_RECV = %w[boxed nilable rbs].freeze
def form(c)
  r = c.realized
  if r[:recv] == 'typed'
    ARGS.any? { |a| r[a].to_s.start_with?('boxed') } ? 'boxed arg' : 'all typed'
  else
    VALUE_RECV.include?(r[:recv]) ? 'value recv' : 'nil/other'
  end
end

FORMS = ['all typed', 'boxed arg', 'value recv', 'nil/other'].freeze
pct = ->(n, d) { d.zero? ? '-' : format('%.1f%%', 100.0 * n / d) }

puts "#{cases.size} cases of #{cases.map { |c| c.realized[:op] }.uniq.size} ops; " \
     "#{tier.size} findings (#{tier.values.tally.sort.map { |k, v| "#{k} #{v}" }.join(', ')}), " \
     "#{interactions} interactions of several cases (not split)"
puts "#{tier.keys.count { |id| !by_id.key?(id) }} findings name a case id the generator does not make" if tier.keys.any? { |id| !by_id.key?(id) }

%w[wrong refused].each do |t|
  bad = cases.select { |c| tier[c.id] == t }
  puts
  puts "## #{t}: #{bad.size} cases"
  puts
  puts '| form | cases | of them ' + t + ' | rate | share of ' + t + ' |'
  puts '|---|---|---|---|---|'
  FORMS.each do |fm|
    all = cases.count { |c| form(c) == fm }
    n = bad.count { |c| form(c) == fm }
    puts "| #{fm} | #{all} | #{n} | #{pct.(n, all)} | #{pct.(n, bad.size)} |"
  end
  puts
  puts '| receiver | cases | of them ' + t + ' | rate |'
  puts '|---|---|---|---|'
  BuiltinRowGen::FACTORS.to_h[:recv].each do |lv|
    all = cases.count { |c| c.realized[:recv] == lv }
    n = bad.count { |c| c.realized[:recv] == lv }
    puts "| #{lv} | #{all} | #{n} | #{pct.(n, all)} |"
  end

  ops = cases.group_by { |c| c.realized[:op] }
  status = ops.transform_values do |cs|
    b = cs.select { |c| tier[c.id] == t && form(c) != 'nil/other' }
    if b.empty? then 'none'
    elsif b.any? { |c| form(c) == 'all typed' } then 'typed too'
    elsif cs.none? { |c| form(c) == 'all typed' } then 'form only, no typed case'
    else 'form only'
    end
  end
  puts
  puts "ops by where they go #{t} (nil/other cases left out): " +
       status.values.tally.sort_by { |_, v| -v }.map { |k, v| "#{k} #{v}" }.join(', ')
  puts "ops that go #{t} in a nil/other case: " +
       ops.count { |_, cs| cs.any? { |c| tier[c.id] == t && form(c) == 'nil/other' } }.to_s
  next unless tsv

  File.open("#{tsv}.#{t}.tsv", 'w') do |io|
    io.puts(['op', 'status', *FORMS.flat_map { |fm| ["#{fm} cases", "#{fm} #{t}"] }].join("\t"))
    ops.each do |op, cs|
      io.puts([op, status[op], *FORMS.flat_map do |fm|
        mine = cs.select { |c| form(c) == fm }
        [mine.size, mine.count { |c| tier[c.id] == t }]
      end].join("\t"))
    end
  end
end
