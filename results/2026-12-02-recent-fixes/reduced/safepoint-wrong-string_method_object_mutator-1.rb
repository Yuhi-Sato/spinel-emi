s = +("emi".dup; "abc")
t = s
("emi".dup; ("emi".dup; s).method(:<<)).call((Object.new; "!"))
p ("emi".dup; t)
