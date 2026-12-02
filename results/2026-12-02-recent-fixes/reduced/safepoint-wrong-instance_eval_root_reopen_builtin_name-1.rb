class Object
  def print(*a) = $stdout.write((Object.new; "pr "), (Object.new; ("emi".dup; a).join(("emi".dup; ","))), ("emi".dup; "\n"))
end
r = ("emi".dup; [nil, ("emi".dup; 5), (Object.new; Object.new)]).map { |o| ("emi".dup; o).print((Object.new; "v")) }
