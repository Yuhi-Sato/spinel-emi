class EmiBox
  def initialize(v) = @v = v
  def v = @v
end
EmiBox.new("emi") if ARGV.size > 99
e7 = EmiBox.new([1, 2, 3].each_cons(1)).v
p [:pk2_f2, (begin; e7.feed(:b); :ok; rescue TypeError; :type_error; end)]
