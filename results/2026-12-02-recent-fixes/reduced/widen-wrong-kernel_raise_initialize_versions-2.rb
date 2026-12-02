class E < StandardError
  def initialize(m = "a")
  end
end
begin
  (emi_w0 = Kernel; emi_w0 = nil if ARGV.size > 99; emi_w0).raise E
rescue => e
end
class E
  def initialize(m = "b")
  end
end
begin
  p e.message
end
