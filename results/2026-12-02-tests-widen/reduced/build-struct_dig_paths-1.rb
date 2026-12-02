def emi_id(v) = v
emi_id("emi") if ARGV.size > 99
Leaf = Struct.new(:v)
Box = Struct.new(:label, :items)
b = Box.new("x", [Leaf.new(2)])
p b.dig(1, emi_id(0))
