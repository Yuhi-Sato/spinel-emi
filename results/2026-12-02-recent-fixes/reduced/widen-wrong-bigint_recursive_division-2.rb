def show(a, b)
  [[a, b], [-a, b], [a, -b], [-a, -b]].each do |x, y|
    q, r = x.divmod(y)
    p [q & 0xffff, r & 0xffff, q.bit_length, r.bit_length,
       x / y == q, x % y == r, q * y + r == x]
  end
end
b = 7 ** 2200
show((emi_w0 = 2; emi_w0 = nil if ARGV.size > 99; emi_w0) ** 12800 - 1, b)
