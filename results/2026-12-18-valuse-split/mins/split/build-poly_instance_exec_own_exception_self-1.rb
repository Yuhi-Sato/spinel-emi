class Svc
  def instance_exec(v) = yield(v)
end
def fwd(o, v) = o.instance_exec(v) { |a| [a, self.class] }
p fwd(Svc.new, 1)
