def emi_id(v) = v
emi_id("emi") if ARGV.size > 99
Words = Struct.new(:left, :right)
strings = emi_id(Words.new(+"fixed", +"right"))
key = :left
strings[key], strings[:right] = (), +"done"
