def emi_id(v) = v
S = emi_id(Struct.send(:new, :a, :b))
p S.new(emi_id(1), 2)
