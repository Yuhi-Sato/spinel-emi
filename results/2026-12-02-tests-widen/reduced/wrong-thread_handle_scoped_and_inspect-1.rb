def shape(s)
  s.split(":0x").first.to_s
end
scoped = Thread::Mutex.new
puts shape((emi_w0 = scoped; emi_w0 = nil if ARGV.size > 99; emi_w0).to_s)
