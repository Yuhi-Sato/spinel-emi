# literal: only the Bignum literal table; renumber: the same lines once numbers and hashes in names are masked
# (and in any order); other: anything else
dir = ARGV[0]
norm = ->(l) { l.gsub(/(?<=[_a-z])\h{8}\b/, "H").gsub(/0x\h+/, "0xH").gsub(/_fzl_\h{8}/, "_fzl_H").gsub(/\d+/, "N") }
cls = Hash.new { |h, k| h[k] = [] }
Dir.glob("#{dir}/*.diff").each do |f|
  ls = File.readlines(f, chomp: true, encoding: "BINARY").grep(/^[<>]/)
  a = ls.grep(/^</).map { |l| l[2..].to_s }.reject { |l| l.strip.empty? || l.include?("sp_bigl") }
  b = ls.grep(/^>/).map { |l| l[2..].to_s }.reject { |l| l.strip.empty? || l.include?("sp_bigl") }
  k = if a.empty? && b.empty? then :literal
      elsif a.map(&norm).sort == b.map(&norm).sort then :renumber
      else :other end
  rest = (b.map(&norm) - a.map(&norm)).size + (a.map(&norm) - b.map(&norm)).size
  cls[k] << [File.basename(f, ".diff"), rest]
end
cls.each { |k, v| puts "#{k}: #{v.size}" }
o = cls[:other].sort_by { |_, n| -n }
File.write("#{dir}.other2.txt", o.map { |n, c| "#{c}\t#{n}" }.join("\n") + "\n")
dyn = o.count { |n, _| n =~ /send|delegat|method_missing|dynamic|forward|public_method|weakref|dsend/ }
puts "other whose name suggests a dynamic send or delegation: #{dyn}"
