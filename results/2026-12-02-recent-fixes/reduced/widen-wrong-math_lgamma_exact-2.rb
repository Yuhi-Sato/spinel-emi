def emi_y(v) = yield(v)
emi_y("emi") { |emi_v| emi_v } if ARGV.size > 99
p emi_y(Math) { |emi_v| emi_v }.lgamma(1.0), Math.lgamma(2.0), { k: Math.lgamma(1e-10), j: nil }[:k]
