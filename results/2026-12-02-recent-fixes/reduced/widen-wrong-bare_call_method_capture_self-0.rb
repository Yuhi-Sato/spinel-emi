def emi_y(v) = yield(v)
emi_y("emi") { |emi_v| emi_v } if ARGV.size > 99
class McA
  def run = hook
  def hook = :a
end
class McB < McA
  def run = :b
end
p emi_y(McB.new) { |emi_v| emi_v }.method(:run).super_method.call
