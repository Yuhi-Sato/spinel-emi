# cdiff2/all.tsv: path ment | master rc t l d | none rc t l d | boxed rc t l d | all rc t l d
dir = ARGV[0]
rows = File.readlines("#{dir}/all.tsv", chomp: true).map { |l| l.split("\t") }
B = %w[master none boxed all]
col = ->(r, b, k) { r[2 + B.index(b) * 4 + k] }   # k: 0 rc, 1 t, 2 l, 3 d
puts "programs: #{rows.size}"
B.each do |b|
  fail_ = rows.count { |r| col[r, b, 0] != "0" }
  t = rows.sum { |r| col[r, b, 1].to_f }
  puts format("%-6s refused/failed %5d  CPU %8.1f s", b, fail_, t)
end
%w[none boxed all].each do |b|
  diff = rows.select { |r| col[r, b, 3].to_i > 0 }
  newfail = rows.count { |r| col[r, "master", 0] == "0" && col[r, b, 0] != "0" }
  fixedfail = rows.count { |r| col[r, "master", 0] != "0" && col[r, b, 0] == "0" }
  ment0 = diff.count { |r| r[1] == "0" }
  dl = diff.sum { |r| col[r, b, 3].to_i }
  puts "#{b}: C differs in #{diff.size} (#{ment0} whose own file names none of the eight); diff lines #{dl}; newly refused #{newfail}, newly compiled #{fixedfail}"
  # by part
  parts = diff.group_by { |r| r[0].split("/").first }
  puts "   by part: " + parts.map { |k, v| "#{k} #{v.size}" }.join(", ")
  # compile time ratio, programs that take >= 0.2 s on master
  big = rows.select { |r| col[r, "master", 1].to_f >= 0.2 && col[r, b, 0] == "0" && col[r, "master", 0] == "0" }
  rat = big.map { |r| [col[r, b, 1].to_f / col[r, "master", 1].to_f, r[0], col[r, "master", 1], col[r, b, 1]] }.sort
  tm = big.sum { |r| col[r, "master", 1].to_f }; tb = big.sum { |r| col[r, b, 1].to_f }
  puts format("   CPU over %d programs >= 0.2 s: master %.1f s, %s %.1f s (%+.1f%%)", big.size, tm, b, tb, (tb / tm - 1) * 100)
  puts "   slowest ratios: " + rat.last(5).reverse.map { |x, p, a, c| "#{p} #{a}->#{c}" }.join("; ")
  ident_ct = rows.select { |r| col[r, b, 3] == "0" && col[r, "master", 1].to_f >= 0.2 }
  if ident_ct.any?
    a = ident_ct.sum { |r| col[r, "master", 1].to_f }; c = ident_ct.sum { |r| col[r, b, 1].to_f }
    puts format("   (same C, >= 0.2 s: %d programs, master %.1f s, %s %.1f s, %+.1f%%: the noise)", ident_ct.size, a, b, c, (c / a - 1) * 100)
  end
end
