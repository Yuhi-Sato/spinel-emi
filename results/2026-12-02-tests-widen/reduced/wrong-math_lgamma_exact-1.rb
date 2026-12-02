class EmiBox
  def initialize(v) = @v = v
  def v = @v
end
EmiBox.new("emi") if ARGV.size > 99
p Math.lgamma(1.0), Math.lgamma(2.0), EmiBox.new(Math).v.lgamma(1e-10)
