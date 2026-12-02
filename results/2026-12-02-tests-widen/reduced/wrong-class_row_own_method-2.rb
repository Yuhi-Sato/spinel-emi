class Own
end
class Plain; end
p (emi_w0 = Plain; emi_w0 = nil if ARGV.size > 99; emi_w0).__send__(:inherited, Own)
