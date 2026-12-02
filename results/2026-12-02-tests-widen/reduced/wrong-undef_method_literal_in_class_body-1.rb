class Base
  def rules = 2
end
class Narrow < Base
  undef_method :rules
end
begin
  [Narrow, []][0].new.rules
rescue NoMethodError
  puts "NoMethodError"
end
