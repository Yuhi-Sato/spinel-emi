def emi_y(v) = yield(v)
s = emi_y([+"a", 1]) { |emi_v| emi_v }.first
s.method(:concat).call("b")
w = +"hi"
p w
class Box
end
s = +"ab"
