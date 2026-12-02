class EmiBox
  def initialize(v) = @v = v
  def v = @v
end
b = EmiBox.new(BasicObject).v.new
def catch_nm
end
p [:own_ie, b.instance_eval { self.equal?(b) }, b.instance_exec(40) { |x| x + 2 }]
