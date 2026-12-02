def emi_y(v) = yield(v)
emi_y("emi") { |emi_v| emi_v } if ARGV.size > 99
h4 = { 1 => 2 }
emi_y(h4) { |emi_v| emi_v }["x"] = 3
p h4
