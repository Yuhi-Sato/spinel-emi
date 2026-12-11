# Classify the boxed-only differences: block added, block removed, arity, other; count distinct methods per family.
s = ARGV[0]
only = {}
File.readlines(File.join(s, 'diffs.tsv'), chomp: true).drop(1).each do |l|
  op, cnt, blk, cat = l.split("\t")
  only[[op, cnt, blk]] = true if cat == 'boxed only wrong'
end
# The names that builtin_read_ignores_block and builtin_write_ignores_block list after fe677af4f (the
# boxed-ignored-block branch, not merged on 2026-12-12): a boxed receiver drops a block given to them.
PR = %w[insert pop shift clear compact! delete_at flatten! reverse! rotate! shuffle! slice! assoc rassoc sample deconstruct to_ary
        take slice first last drop values_at pack at dig include? join delete! squeeze squeeze! bytesplice match? start_with? end_with?
        compact rotate flatten transpose rehash lazy chain fdiv quo div divmod modulo remainder to_s inspect digits to_r]
res = Hash.new { |h, k| h[k] = {} }
cases = Hash.new(0)
Dir.glob(File.join(s, 'boxed', '**', '*.rb')).each do |f|
  lines = File.readlines(f, chomp: true)
  m = lines[0].match(/\A# ([\w-]+): case (\d+): (\S+)(.*)/) or next
  label, _, op, rest = m.captures
  kv = rest.scan(/(\w+)=(\S+)/).to_h
  key = [op, kv['count'] || 'exact', kv['block'] || 'base']
  next unless only[key]
  call = lines.find { |x| x =~ /\A\s+x = r\./ }.to_s
  has_blk = call.include?('{ |') || call.include?('{|') || call.include?('&')
  why = lines[1].sub(/\A# /, '')
  cls = if why == 'spurious-raise(NoMethodError)' && kv['block'] == 'other' && has_blk then 'A block added -> NoMethodError'
        elsif why == 'spurious-raise(NoMethodError)' && kv['block'] == 'other' then 'B block dropped -> NoMethodError'
        elsif why =~ /->NoMethodError/ then 'C wrong argc/type -> NoMethodError'
        elsif why =~ /no-raise\(ArgumentError\)/ then 'D wrong argc accepted'
        elsif label == 'link-error' then 'E C build fails'
        else 'F other'
        end
  fam = op[/\A[^#]+/]; name = op[/#(.*?)\/\d+\z/, 1]
  res[[cls, fam]][name] = true
  cases[[cls, fam]] += 1
end
res.keys.sort.each do |k|
  names = res[k].keys.sort
  extra = k[0].start_with?('A') ? "  (not in fe677af4f's lists: #{(names - PR).size})" : ''
  puts "#{k[0]} | #{k[1]}: #{cases[k]} cases, #{names.size} methods#{extra}"
  puts "    #{names.join(' ')}"
end
tot = Hash.new { |h, c| h[c] = {} }
res.each { |(c, f), h| h.each_key { |n| tot[c]["#{f}##{n}"] = true } }
tot.sort.each { |c, h| puts "TOTAL #{c}: #{h.size} methods, #{cases.select { |(cc, _), _| cc == c }.values.sum} cases" }
