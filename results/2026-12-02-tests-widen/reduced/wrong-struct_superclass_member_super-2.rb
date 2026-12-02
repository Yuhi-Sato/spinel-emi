class EmiBox
  def initialize(v) = @v = v
  def v = @v
end
class Point < Struct.new(:x, :y)
  def y=(v)
  end
end
class Pair < Struct.new(EmiBox.new(:a).v, :b, keyword_init: true)
end
p Pair.new(a: 7, b: 1).a
class Pt < Data.define(:x)
end
