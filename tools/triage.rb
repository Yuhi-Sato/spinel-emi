# Summarise an EMI output directory: one line per case with its edits and the first difference / C error.
# ruby tools/triage.rb out/delete [more dirs]
Encoding.default_external = 'UTF-8'
ARGV.each do |out|
  Dir.glob(File.join(out, '*/*/')).sort.each do |d|
    tier = File.basename(File.dirname(d))
    # a build may print freed memory under GC stress: bytes that are not UTF-8 are shown as \xDB
    read = ->(name) { File.read(File.join(d, name)).scrub { |b| b.bytes.map { |x| format('\\x%02X', x) }.join } }
    edits = read['edits.txt'].lines.map(&:strip).join(' | ')
    detail =
      case tier.delete_prefix('widen_')
      when 'wrong', 'stress_wrong'
        exp = read['expected.txt'].lines
        got = read['got.txt'].lines
        i = exp.zip(got).index { |a, b| a != b } || [exp.size, got.size].min
        "line #{i + 1}: expected #{exp[i].to_s.strip[0, 60].inspect} got #{got[i].to_s.strip[0, 60].inspect}"
      when 'build', 'compile_timeout'
        read['err.txt'].lines.grep(/error:|^spinel:/).first.to_s.strip[0, 140]
      else
        # the first line that says something: the report of Spinel's GC checks starts with an empty one
        read['err.txt'].split("--- stderr\n", 2)[1].to_s.lines.grep(/\S/).first.to_s.strip[0, 140]
      end
    puts "#{tier}\t#{File.basename(d)}\t#{detail}\n\t\t#{edits[0, 300]}"
  end
end
