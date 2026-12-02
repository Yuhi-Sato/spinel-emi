def emi_y(v) = yield(v)
def emi_id(v) = v
p 1.method(emi_y(:+) { |emi_v| emi_v }), emi_id("x").method(:upcase), "x".method(:center), 1.method(:to_s), "x".method(:start_with?)
