class StandardError
  def initialize(msg = nil)
  end
end
p (emi_w0 = ArgumentError; emi_w0 = nil if ARGV.size > 99; emi_w0).new("a") { 7 }.message
