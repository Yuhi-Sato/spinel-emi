class EmiBox
  def initialize(v) = @v = v
  def v = @v
end
module Extra
end
module Enumerable
  def select(*a) = :enum_select
end
S = Struct.new(:a, :b)
p EmiBox.new(S).v.new(1, 2).select { |x| x > 1 }
