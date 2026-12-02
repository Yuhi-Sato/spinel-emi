class EmiBox
  def initialize(v) = @v = v
  def v = @v
end
class C
  def []=(k, v)
  end
end
begin
end
S = EmiBox.new(Struct).v.new(:a, :b)
s = [S.new(1, 2), 1].first
p s[:a], s["b"], s[0]
class D
end
