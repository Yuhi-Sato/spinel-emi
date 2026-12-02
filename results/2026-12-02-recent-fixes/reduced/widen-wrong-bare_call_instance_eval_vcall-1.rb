def emi_id(v) = v
emi_id("emi") if ARGV.size > 99
class A
end
class Cell
  def tap_it(&b) = instance_exec(&b)
end
p emi_id(Cell.new).tap_it { (zz rescue $!.message) }
