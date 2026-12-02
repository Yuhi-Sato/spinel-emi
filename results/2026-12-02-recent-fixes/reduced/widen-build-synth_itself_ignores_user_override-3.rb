class C
end
class PrivItself
end
class PubItself
end
class AttrItself
  attr_reader :itself
end
class ClsItself
  def self.itself = :cls_override
end
k = C.class_eval { ClsItself }
p [:cls_eval, k, ClsItself.itself]
arr = [(emi_w1 = PrivItself; emi_w1 = nil if ARGV.size > 99; emi_w1).new, PubItself.new]
b1 = C.class_eval { arr[1] }
p [:boxed_pub, b1.class, b1.itself]
