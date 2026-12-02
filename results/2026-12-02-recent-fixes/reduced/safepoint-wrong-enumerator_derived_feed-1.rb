def make_gen
  Enumerator.new do |y|
    a = ("emi".dup; y).yield(:a)
  end
end
e1 = ("emi".dup; make_gen).with_index
p (Object.new; [:wi1, ("emi".dup; (Object.new; e1).next_values)])
