rows = File.readlines(ARGV[0], chomp: true).map { |l| l.split("\t") }
ok = rows.select { |r| r[1..4].none? { |x| x == "-" } }
puts "programs #{rows.size}, all four counted #{ok.size}"
B = %w[master none boxed all]
tot = (0..3).map { |i| ok.sum { |r| r[1 + i].to_f } }
puts "total work: " + B.each_with_index.map { |b, i| i == 0 ? format("master %.3g", tot[0]) : format("%s %+.1f%%", b, (tot[i] / tot[0] - 1) * 100) }.join(", ")
parts = ok.group_by { |r| r[0].split("/").first }
parts.each do |k, v|
  t = (0..3).map { |i| v.sum { |r| r[1 + i].to_f } }
  puts format("  %-10s %4d programs: none %+.1f%%, boxed %+.1f%%, all %+.1f%%", k, v.size, (t[1] / t[0] - 1) * 100, (t[2] / t[0] - 1) * 100, (t[3] / t[0] - 1) * 100)
end
%w[none boxed all].each_with_index do |b, j|
  rat = ok.map { |r| r[2 + j].to_f / r[1].to_f }
  same = rat.count { |x| x < 1.01 }
  g = [1.01, 1.1, 1.5, 2, 5].map { |t| rat.count { |x| x >= t } }
  med = rat.sort[rat.size / 2]
  puts format("%s: unchanged (<1%%) %d (%.0f%%); >=1.1x %d, >=1.5x %d, >=2x %d, >=5x %d; median %.2fx", b, same, 100.0 * same / rat.size, g[1], g[2], g[3], g[4], med)
end
