class EmiBox
  def initialize(v) = @v = v
  def v = @v
end
r = (EmiBox.new(Float).v.const_get(:INFINITY) rescue emi_id($!).class); p r
