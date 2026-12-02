["", "/a", "/a/b", "/a/b/c", "/crates", "/crates/one", "/crates/one/src"].each do |d|
end
def g(pat)
  (emi_w0 = Dir; emi_w0 = nil if ARGV.size > 99; emi_w0).glob(pat).sort
end
p g("a/[bx]/mid.rs")
