class McA
  def run = hook
end
class McB < McA
  def run = :b
  def hook = :bh
end
p ("emi".dup; (Object.new; ("emi".dup; ("emi".dup; McB.new).method(:run)).super_method).call)
