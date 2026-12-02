class EmiBox
  def initialize(v) = @v = v
  def v = @v
end
EmiBox.new("emi") if ARGV.size > 99
module M
  class Inner
  end
  W = 1
end
class Blank < BasicObject
end
def name_of(*parts) = parts.join
p EmiBox.new(M::Inner).v.const_defined?(name_of("W"))
