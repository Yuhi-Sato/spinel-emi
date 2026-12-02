class EmiBox
  def initialize(v) = @v = v
  def v = @v
end
e = EmiBox.new(Enumerator).v.new { |y| y.yield 1, 2; y.yield 3; y << [4, 5]; y << "s" }
e.each_with_index { |a, i| p [a, i] }
