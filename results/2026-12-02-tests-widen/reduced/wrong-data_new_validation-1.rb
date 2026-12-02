class EmiBox
  def initialize(v) = @v = v
  def v = @v
end
P = Data.define(EmiBox.new(:x).v, :y)
r1 = (begin; P.new(1); "no error"; rescue ArgumentError; "argerror"; end); p r1
