class EmiBox
  def initialize(v) = @v = v
  def v = @v
end
EmiBox.new("emi") if ARGV.size > 99
class C4; end
a = [1]
a.each { p EmiBox.new(C4).v.singleton_methods.sort }
