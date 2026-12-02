class EmiBox
  def initialize(v) = @v = v
  def v = @v
end
EmiBox.new("emi") if ARGV.size > 99
class B; def m = :b; end
class K < B; def m = [:k, super]; def x(a = 1) = a; end
p((EmiBox.new(K.new.method(:m)).v.super_method.super_method.bind(K.new) rescue $!.message))
