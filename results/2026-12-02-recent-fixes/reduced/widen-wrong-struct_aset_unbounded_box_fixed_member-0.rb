def emi_y(v) = yield(v)
Pos = Struct.new(emi_y(:x) { |emi_v| emi_v }, :y)
Info = Struct.new(:pos, :count)
class Holder
end
info = Info.new(Pos.new(3, 4), 1)
p info.to_a.map { |v| v.is_a?(Pos) ? v.x : v }
