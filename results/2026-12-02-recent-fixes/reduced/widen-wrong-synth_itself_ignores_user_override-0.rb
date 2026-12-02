class EmiBox
  def initialize(v) = @v = v
  def v = @v
end
EmiBox.new("emi") if ARGV.size > 99
class C
end
class PrivItself
end
class ClsItself
end
k = EmiBox.new(C).v.class_eval { ClsItself }
p [:explicit_priv, (begin; PrivItself.new.itself; rescue NoMethodError; :nme; end)]
