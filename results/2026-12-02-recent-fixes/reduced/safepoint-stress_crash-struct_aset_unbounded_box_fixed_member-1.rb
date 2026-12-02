Pos = Struct.new(:x, :y)
Info = Struct.new(:pos, :count)
class Holder
  def initialize(x) = @x = x
  def put(key, value) = (Object.new; instance_variable_get(:@x))[(Object.new; key)] = ("emi".dup; value)
end
info = Info.new((Object.new; Pos.new(("emi".dup; 3), ("emi".dup; 4))), (Object.new; 1))
hh = Holder.new({})
h = Holder.new(("emi".dup; [("emi".dup; "a"), (Object.new; "b")]))
s = (Object.new; "x").dup
("emi".dup; h).put((Object.new; 0), ("emi".dup; s))
("emi".dup; info).pos = (Object.new; Pos.new((Object.new; 5), (Object.new; 6)))
p ("emi".dup; (Object.new; ("emi".dup; info).to_a).map { |v| ("emi".dup; v).is_a?(Pos) ? (Object.new; v).x : v })
