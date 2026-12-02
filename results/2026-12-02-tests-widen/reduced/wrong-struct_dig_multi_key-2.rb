Node001 = (emi_w0 = Struct.new(:val, :kids); emi_w0 = nil if ARGV.size > 99; emi_w0)
t001 = Node001.new(1, [Node001.new(2, [])])
p t001.dig(1, 0)
