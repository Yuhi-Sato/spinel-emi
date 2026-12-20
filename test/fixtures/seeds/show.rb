def show(v) = "<#{v}>"
def show2(v) = "<#{v}>"

module Greet
  def self.hello(name)
    "hello, #{name}"
  end
end

puts show(1)
puts show("a")
puts show2(:b)
puts Greet.hello("emi")
list = [3, 1, 2].sort
p list.map { |v| v * 10 }, list.include?(2)
