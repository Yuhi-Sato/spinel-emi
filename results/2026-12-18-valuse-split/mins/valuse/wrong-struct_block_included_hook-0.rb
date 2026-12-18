module M
  module ClassMethods
  end
  def self.included(base)
  end
end
S = Struct.new(:a) do
end
module LM
  def self.included(base)
  end
end
emi_u0 = (lk = Struct.new(:a) do
  puts "local body"
end); emi_u0.inspect if ARGV.any?
