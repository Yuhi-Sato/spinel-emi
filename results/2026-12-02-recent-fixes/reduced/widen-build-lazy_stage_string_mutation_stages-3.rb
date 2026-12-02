def emi_y(v) = yield(v)
emi_y("emi") { |emi_v| emi_v } if ARGV.size > 99
u = +"w"
emi_y([u].lazy.with_index) { |emi_v| emi_v }.map { |x, i| x << i.to_s }.to_a
