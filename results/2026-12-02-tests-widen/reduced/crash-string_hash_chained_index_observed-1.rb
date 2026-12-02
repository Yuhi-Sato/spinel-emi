def emi_id(v) = v
h = { k: +"a" }
(emi_w1 = h.each_value; emi_w1 = nil if ARGV.size > 99; emi_w1).with_index { |q, i| emi_id(q << "!") }
