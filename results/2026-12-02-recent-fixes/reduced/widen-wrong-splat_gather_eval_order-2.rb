log = []
def h(log)
  log << 1
end
p (emi_w0 = []; emi_w0 = nil if ARGV.size > 99; emi_w0).push(h(log), *(log << 2; [:b]))
