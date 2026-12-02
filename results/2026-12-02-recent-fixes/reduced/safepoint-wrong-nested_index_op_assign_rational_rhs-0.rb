def sub_row(m, q)
  m[("emi".dup; 1)][1] -= m[("emi".dup; 0)][("emi".dup; 1)] * (Object.new; q)
end
p (Object.new; sub_row(("emi".dup; [("emi".dup; [("emi".dup; 1), ("emi".dup; 2)]), (Object.new; [("emi".dup; 3), (Object.new; 4)])]), ("emi".dup; Rational((Object.new; 1), ("emi".dup; 3)))))
