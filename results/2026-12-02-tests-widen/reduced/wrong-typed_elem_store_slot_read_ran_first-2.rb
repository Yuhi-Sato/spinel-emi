def emi_y(v) = yield(v)
emi_y("emi") { |emi_v| emi_v } if ARGV.size > 99
class Box
  def insert_typed = (a = ["x"]; emi_y(a) { |emi_v| emi_v }.insert(1, @s, (@s = +"i2"; "w")); a)
end
p Box.new.insert_typed
