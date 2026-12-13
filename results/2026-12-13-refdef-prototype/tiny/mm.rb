class W
  def method_missing(m, *a, &b) = [1, 2, 3].__send__(m, *a, &b)
end
def id(v) = v
id("x") if ARGV.size > 99
p id(W.new).first
