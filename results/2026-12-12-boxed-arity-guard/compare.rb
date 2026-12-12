# compare.rb [--skip-random] BEFORE_DIR AFTER_DIR: per family, the findings (category, kind) of each case
# before and after. --skip-random leaves out Array#sample and #shuffle(!), whose answers are random draws.
SKIP_RANDOM = !ARGV.delete("--skip-random").nil?
before, after = ARGV
def load(dir)
  h = {}
  Dir.glob("#{dir}/*/probe/*/case_*.rb").each do |f|
    fam = f.split("/")[-4]
    cat = f.split("/")[-2]
    lines = File.foreach(f).first(2)
    head = lines[0].to_s.sub(/^# [a-z-]+: case \d+: /, "").chomp
    kind = lines[1].to_s.sub(/^# /, "").chomp
    next if SKIP_RANDOM && head.match?(%r{\AArray#(sample|shuffle!?)/})
    id = File.basename(f, ".rb")
    h[[fam, id]] = [cat, kind, head]
  end
  h
end
b = load(before); a = load(after)
fixed = b.keys - a.keys
added = a.keys - b.keys
changed = (b.keys & a.keys).select { |k| b[k][0..1] != a[k][0..1] }
puts "before #{b.size} findings, after #{a.size}"
puts "fixed #{fixed.size}, new #{added.size}, changed #{changed.size}"
tally = Hash.new(0)
fixed.each { |k| tally[[k[0], b[k][1]]] += 1 }
puts "-- fixed by family and kind"
tally.sort_by { |k, v| -v }.each { |k, v| puts "  #{v}\t#{k[0]}\t#{k[1]}" }
puts "-- new"
added.sort.each { |k| puts "  #{k[0]} #{k[1]}\t#{a[k][1]}\t#{a[k][2]}" }
puts "-- changed"
changed.sort.each { |k| puts "  #{k[0]} #{k[1]}\t#{b[k][1]} -> #{a[k][1]}\t#{a[k][2]}" }
