class EmiBox
  def initialize(v) = @v = v
  def v = @v
end
z = []
r = EmiBox.new("a".upto("c") { |s| z << s }).v
w = []
EmiBox.new("aa").v.upto("ac") { |s| w << s }
