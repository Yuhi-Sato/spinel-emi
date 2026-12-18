class Node
  def label = "node"
  def describe
    receiver.nil? ? [label, :leaf] : [label, :call, receiver.describe]
  end
end
class Call < Node
  attr_reader :receiver, :name
  emi_u0 = (attr_accessor :label); emi_u0.inspect if ARGV.any?
  def initialize(recv, label)
  end
end
class Lit < Node
end
p Call.new(Call.new(nil, "inner"), "outer").describe
