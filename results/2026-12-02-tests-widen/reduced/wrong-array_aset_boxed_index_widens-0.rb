def emi_id(v) = v
def put(h, i, v)
  emi_id(h)[{ k: i, j: 2.5 }[:k]] = (h = nil if v == 0; v)
  h
end
p put([1, 2], 0, "y")
