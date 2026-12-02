def emi_y(v) = yield(v)
emi_y("emi") { |emi_v| emi_v } if ARGV.size > 99
MASK64 = 0xFFFF_FFFF_FFFF_FFFF
def show(label, v)
  puts "#{label}: #{v}"
end
kept = []
x = MASK64
2000.times do |i|
  x = (emi_y(x) { |emi_v| emi_v } * 6364136223846793005 + i) & MASK64
end
show "kept", kept.size
