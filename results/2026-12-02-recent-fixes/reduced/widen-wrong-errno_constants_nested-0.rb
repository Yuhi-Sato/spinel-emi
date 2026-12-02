class EmiBox
  def initialize(v) = @v = v
  def v = @v
end
EmiBox.new("emi") if ARGV.size > 99
module App; module Errno; X = 1; end; end
p EmiBox.new(App::Errno).v.const_defined?(:ENOENT)
