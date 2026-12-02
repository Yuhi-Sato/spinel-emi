class EmiBox
  def initialize(v) = @v = v
  def v = @v
end
EmiBox.new("emi") if ARGV.size > 99
p EmiBox.new("a b".split.dup).v.concat([1, :x])
