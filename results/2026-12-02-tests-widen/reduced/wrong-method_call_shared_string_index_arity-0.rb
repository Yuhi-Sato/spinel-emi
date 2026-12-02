class EmiBox
  def initialize(v) = @v = v
  def v = @v
end
s = String.new("hello")
m = { k: s, j: [] }[:k].method(:[])
p EmiBox.new(m).v.call(1), m.call(1, 3)
begin
end
