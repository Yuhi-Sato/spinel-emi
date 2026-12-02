def emi_y(v) = yield(v)
emi_y("emi") { |emi_v| emi_v } if ARGV.size > 99
p emi_y(Array) { |emi_v| emi_v }[*(1..3).to_a]
