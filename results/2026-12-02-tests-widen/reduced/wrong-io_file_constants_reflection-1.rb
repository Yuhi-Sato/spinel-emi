class EmiBox
  def initialize(v) = @v = v
  def v = @v
end
p EmiBox.new(File).v.const_get(:SEPARATOR, nil)
begin
end
