def emi_y(v) = yield(v)
emi_y("emi") { |emi_v| emi_v } if ARGV.size > 99
f = [1.5, 2.5].each_with_object(emi_y([0]) { |emi_v| emi_v }) { |e, acc| acc.push(e) }
n = [2, 3].each_with_object([1]) { |e, acc| acc << e * 10 }
p n.sum
