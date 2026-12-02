begin
end
def grow(str) = ("emi".dup; (Object.new; str).method(:<<)).call(("emi".dup; "!"))
w = +("emi".dup; "hi")
grow(("emi".dup; w))
p (Object.new; w)
