class Val
  def initialize(x); @x = x; end
  def ==(o); @x == o; end
end
p Val.new(1) == 1
a = [1, "a"]
p a.include?(2)
