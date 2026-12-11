# Pair the typed and boxed shape-probe runs case by case: op x count x block.
root, s = ARGV
require File.join(root, 'tools', 'builtin_row_gen.rb')
g = BuiltinRowGen
re = /^(Array|Hash|String|Range|Range\(String\)|Range\(Float\))#/
g.choose_ops(re, nil)
shapes = {}
%w[typed boxed].each do |r|
  only = g.pins("recv=#{r},sample=s0,a0=typed,a1=typed,a2=typed,wval=str,wrap=none,mode=default")
  g.covering_cases(2, 1, 100, only).first.each { |c| (shapes[[c.realized[:op], c.realized[:count], c.realized[:block]]] ||= {})[r] = 'ok' }
end
%w[typed boxed].each do |r|
  Dir.glob(File.join(s, r, '**', '*.rb')).each do |f|
    l1, l2 = File.foreach(f).first(2)
    m = l1.match(/\A# ([\w-]+): case \d+: (\S+)(.*)/) or next
    label, op, rest = m.captures
    kv = rest.scan(/(\w+)=(\S+)/).to_h
    key = [op, kv['count'] || 'exact', kv['block'] || 'base']
    (shapes[key] ||= {})[r] = "#{label} #{l2.to_s.sub(/\A# /, '').strip}"
  end
end
fam = ->(op) { op[/\A[^#]+/] }
out = Hash.new { |h, k| h[k] = Hash.new(0) }
ops_diff = Hash.new { |h, k| h[k] = {} }
lines = []
shapes.each do |(op, cnt, blk), v|
  t, b = v['typed'], v['boxed']
  next unless t && b
  shape = cnt == 'exact' && blk == 'base' ? 'baseline' : (blk == 'other' ? (cnt == 'exact' ? 'block' : 'block+count') : 'count')
  cat = if t == 'ok' && b == 'ok' then 'both ok'
        elsif t == 'ok' then 'boxed only wrong'
        elsif b == 'ok' then 'typed only wrong'
        elsif t.split.first == b.split.first && t.split[1] == b.split[1] then 'both wrong, same'
        else 'both wrong, differ'
        end
  out[[fam[op], shape]][cat] += 1
  if cat =~ /only|differ/
    ops_diff[fam[op]][op.sub(%r{/\d+\z}, '')] = true
    lines << [op, cnt, blk, cat, t, b].join("\t")
  end
end
File.write(File.join(s, 'diffs.tsv'), "op\tcount\tblock\tcategory\ttyped\tboxed\n" + lines.sort.join("\n") + "\n")
cats = ['both ok', 'boxed only wrong', 'typed only wrong', 'both wrong, same', 'both wrong, differ']
puts "family/shape\t" + cats.join("\t")
out.keys.sort.each { |k| puts "#{k.join('/')}\t" + cats.map { |c| out[k][c] }.join("\t") }
ops_diff.each { |f, h| puts "#{f}: #{h.size} methods with a typed/boxed difference" }
