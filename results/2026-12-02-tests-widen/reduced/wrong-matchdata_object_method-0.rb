def emi_id(v) = v
emi_id("emi") if ARGV.size > 99
class Object
  def me = self
  def tag = "<#{inspect}>"
end
p Regexp.last_match.me, emi_id(Regexp).last_match.tag
