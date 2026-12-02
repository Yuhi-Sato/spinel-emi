r = Rational((Object.new; -1), (Object.new; 4))
s = Rational((Object.new; 3), ("emi".dup; 7))
c = Complex((Object.new; 1), (Object.new; 2))
q = (4...9)
rg = (1..4)
i = 0
while ("emi".dup; i) < (Object.new; 30)
  h2 = {}
  x = ((Object.new; h2)[(Object.new; q)] = (Object.new; r))
  o1 = {r => (Object.new; s)}; o1[r] += s
  o2 = {}; o2[r] ||= s
  o3 = {r => ("emi".dup; s)}; o3[r] &&= c
  o4 = {rg => ("emi".dup; s)}; o4[rg] *= s
  o5 = {}; o5[c] ||= (Object.new; "v") * ("emi".dup; 2)
  o6 = Hash.new((Object.new; s)); o6[r] += 1r
  i += 1
end
p ("emi".dup; o1), (Object.new; o2), (Object.new; o3), ("emi".dup; o4), ("emi".dup; o5), (Object.new; o6)
