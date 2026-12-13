# cases per mode: id => "label kind"
def load(dir)
  h = {}
  Dir.glob("#{dir}/probe/*/*.rb").each do |f|
    l1, l2 = File.foreach(f).first(2)
    id = l1[/case (\d+):/, 1].to_i
    h[id] = { head: l1.sub(/^# /, '').strip, label: l2.sub(/^# /, '').strip, dir: File.basename(File.dirname(f)), file: f }
  end
  h
end
base = load(ARGV[0])
ARGV[1..].each do |m|
  cur = load(m)
  fixed = base.keys - cur.keys
  new_ = cur.keys - base.keys
  changed = (base.keys & cur.keys).select { |k| base[k][:label] != cur[k][:label] }
  puts "== #{File.basename(m)}: #{cur.size} findings; fixed #{fixed.size}, new #{new_.size}, changed #{changed.size}"
  new_.sort.each { |k| puts "  NEW #{cur[k][:head].sub(/output-diff: |compile-error: /, '')} | #{cur[k][:label]}" }
  changed.sort.each { |k| puts "  CHG #{cur[k][:head]} | #{base[k][:label]} -> #{cur[k][:label]}" }
  rest = (base.keys & cur.keys)
  puts "  remaining by op: " + rest.map { |k| base[k][:head][/Array#\S+/] }.tally.sort.map { |o, n| "#{o}=#{n}" }.join(' ')
end
