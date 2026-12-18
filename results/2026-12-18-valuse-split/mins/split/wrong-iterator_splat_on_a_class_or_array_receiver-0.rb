class A
  def self.select(*a) = [:A, a]
end
def call_select_emi0(r, *a) = r.method(:select).call(*a)
p call_select_emi0(A, 3)
begin
end
