def emi_y(v) = yield(v)
tbl = {}
k = "y"
tbl[emi_y(k) { |emi_v| emi_v }] = {"n" => 2}
y = tbl[k]
y["n"] = "two"
p tbl
