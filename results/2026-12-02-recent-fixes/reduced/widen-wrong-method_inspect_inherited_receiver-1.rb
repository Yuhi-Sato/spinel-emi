class EmiBox
  def initialize(v) = @v = v
  def v = @v
end
class B; def x = 1; def m = :b; end
class K < B; def m = [:k, super]; end
def shown(m) = m.inspect.sub(/ \S+:\d+>\z/, ">")
puts shown(K.new.method(EmiBox.new(:m).v).super_method)
