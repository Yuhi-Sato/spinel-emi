class K
  def initialize(v) = (@a = 1; @b = 2.5; @v = v)
  def swap
    emi_u0 = (@a, @b = [@v, :s][0], @v); p emi_u0 if ARGV.any?
    p [@a, @b]
  end
end
K.new(3).swap
K.new(nil).swap
