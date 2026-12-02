module Kernel
end
class P
end
class A < P
end
module M
end
class B
end
[P.new, A.new].each do |o|
  begin
  end
  begin
  end
  p([B.new, 2.5][0].instance_exec(1) { |x| public_send(:respond_to_missing?, :x, false) })
rescue NoMethodError => e
end
