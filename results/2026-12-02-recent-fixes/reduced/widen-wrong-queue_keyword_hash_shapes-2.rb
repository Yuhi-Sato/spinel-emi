def emi_id(v) = v
emi_id("emi") if ARGV.size > 99
def t
  p yield
rescue ArgumentError, ThreadError, TypeError => e
  p [e.class, e.message]
end
def full = emi_id(SizedQueue.new(1)).tap { |q| q << 1 }
o0 = {timeout: 0}
t { full.push(2, true, **o0) }
