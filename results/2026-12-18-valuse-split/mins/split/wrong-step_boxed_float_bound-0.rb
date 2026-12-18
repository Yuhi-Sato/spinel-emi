def m_emi0(l) = 1.step(l, 2) { |v| p v; break if v > 3 }
m_emi0(Float::INFINITY)
