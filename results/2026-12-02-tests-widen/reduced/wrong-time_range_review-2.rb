def emi_y(v) = yield(v)
emi_y("emi") { |emi_v| emi_v } if ARGV.size > 99
ends = [emi_y(Time) { |emi_v| emi_v }.at(0), 5]
begin
  p((ends[0]..ends[1]).size)
rescue ArgumentError => e
end
class Ver
  attr_reader :n
  def initialize(n) = @n = n
  def <=>(o) = o.is_a?(Ver) && n.positive? && o.n.positive? ? n <=> o.n : nil
end
begin
end
r = (Ver.new(1)..Ver.new(5))
case (Ver.new(1)..Ver.new(2))
when r then p :range_subject_matched
else p :range_subject_no
end
