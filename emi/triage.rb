# Summarise an EMI output directory: one line per case with its edits and the first difference / C error.
# ruby emi/triage.rb emi/out-delete [more dirs]
Encoding.default_external = 'UTF-8'
ARGV.each do |out|
  Dir.glob(File.join(out, '*/*/')).sort.each do |d|
    tier = File.basename(File.dirname(d))
    edits = File.read(File.join(d, 'edits.txt')).scrub.lines.map(&:strip).join(' | ')
    detail =
      case tier
      when 'wrong', 'stress_wrong'
        exp = File.read(File.join(d, 'expected.txt')).lines
        got = File.read(File.join(d, 'got.txt')).lines
        i = exp.zip(got).index { |a, b| a != b } || [exp.size, got.size].min
        "line #{i + 1}: expected #{exp[i].to_s.strip[0, 60].inspect} got #{got[i].to_s.strip[0, 60].inspect}"
      when 'build', 'compile_timeout'
        File.read(File.join(d, 'err.txt')).lines.grep(/error:|^spinel:/).first.to_s.strip[0, 140]
      else
        # the first line that says something: the report of Spinel's GC checks starts with an empty one
        File.read(File.join(d, 'err.txt')).split("--- stderr\n", 2)[1].to_s.lines.grep(/\S/).first.to_s.strip[0, 140]
      end
    puts "#{tier}\t#{File.basename(d)}\t#{detail}\n\t\t#{edits[0, 300]}"
  end
end
