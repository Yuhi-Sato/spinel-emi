class EmiBox
  def initialize(v) = @v = v
  def v = @v
end
EmiBox.new("emi") if ARGV.size > 99
w = defined?(::Process::RLIMIT_NPTS) ? ::Process::RLIMIT_NPTS : :none
p((w == :none) == !EmiBox.new(Process).v.const_defined?(:RLIMIT_NPTS))
