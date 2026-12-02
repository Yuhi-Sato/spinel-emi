def emi_y(v) = yield(v)
emi_y("emi") { |emi_v| emi_v } if ARGV.size > 99
def emi_id(v) = v
def crash
  numbers, strings = [], []
  emi_y(numbers) { |emi_v| emi_v } << emi_id(1)
end
p crash
