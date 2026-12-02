class EmiBox
  def initialize(v) = @v = v
  def v = @v
end
Pair = EmiBox.new(Struct).v.new(:a, :b)
pair = Pair.new
p pair
