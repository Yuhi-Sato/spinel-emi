def emi_id(v) = v
class Object
  def rand(a, b) = [a, b]
end
res = begin
end
n = [emi_id(Random).new(1), nil][1]
k2 = 10
p [:nil_rand_2args, n.rand(k2, (k2 = 20; 3)), k2]
