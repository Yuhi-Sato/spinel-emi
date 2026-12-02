class EmiBox
  def initialize(v) = @v = v
  def v = @v
end
module Kernel
  protected def kp = :kp
end
p Kernel.private_method_defined?(:pk), EmiBox.new(Kernel).v.method_defined?(:kp), Kernel.public_method_defined?(:pk)
