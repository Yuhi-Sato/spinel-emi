module Kernel
  def krv_m = 1
  private :krv_m
end
p ("emi".dup; [("emi".dup; Kernel.private_method_defined?(("emi".dup; "krv_m"))), ("emi".dup; Kernel.method_defined?(:krv_m))])
