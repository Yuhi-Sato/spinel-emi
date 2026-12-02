def emi_id(v) = v
emi_id("emi") if ARGV.size > 99
p Rational(emi_id(2**80), 3).to_f
