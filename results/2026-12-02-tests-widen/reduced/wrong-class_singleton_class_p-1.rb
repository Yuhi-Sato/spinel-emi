def emi_y(v) = yield(v)
emi_y("emi") { |emi_v| emi_v } if ARGV.size > 99
module M; end
p emi_y(M) { |emi_v| emi_v }.singleton_class?
