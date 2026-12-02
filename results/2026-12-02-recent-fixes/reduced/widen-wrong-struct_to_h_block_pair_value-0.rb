class EmiBox
end
Point = Struct.new(:x, :y)
pt = Point.new(1, 2)
begin
  { k: pt, j: :emi }[:k].to_h { |k, v| 5 }
rescue TypeError => e
  p e.message
end
