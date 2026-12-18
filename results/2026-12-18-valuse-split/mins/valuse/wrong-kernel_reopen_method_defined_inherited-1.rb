module Kernel
  [(private def kq = 3)]
end
class C; end
class Bl < BasicObject; end
module M; end
ks = [C, Bl, Kernel, Comparable, Object, M, String][0..]
ks.each do |k|
  p [k, k.method_defined?(:kk), k.public_method_defined?(:kk), k.private_method_defined?(:kq),
     k.private_method_defined?(:kp), k.private_method_defined?(:top), k.method_defined?(:kk, false)]
end
