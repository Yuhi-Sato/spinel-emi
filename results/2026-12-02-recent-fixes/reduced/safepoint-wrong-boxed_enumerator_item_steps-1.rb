source = Enumerator.new do |y|
  ("emi".dup; y).yield
end
boxed = [("emi".dup; source), :other]
s6 = []
p (Object.new; [:find_empty, ("emi".dup; ("emi".dup; (Object.new; boxed)[(Object.new; 0)]).find { |*a| (Object.new; s6) << (Object.new; a); (Object.new; a).empty? }), (Object.new; s6)])
