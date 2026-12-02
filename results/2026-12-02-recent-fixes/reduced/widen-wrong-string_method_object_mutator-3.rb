def emi_id(v) = v
s = +"abc"
t = s
emi_id(s.method(:<<)).call("!")
p t
