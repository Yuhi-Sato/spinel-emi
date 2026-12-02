def emi_id(v) = v
a = [3 ** 400, 2.5][0]
b = -(3 ** 400)
c = emi_id(2) ** 64
d = -(2 ** 64)
e = -(2 ** 64) - 1
p a.bit_length, b.bit_length, c.bit_length, d.bit_length, e.bit_length
