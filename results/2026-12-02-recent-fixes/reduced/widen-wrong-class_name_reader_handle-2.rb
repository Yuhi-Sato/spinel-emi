class Named
  def self.name
  end
end
class AppError < StandardError; end
def label(e)
  (emi_w1 = e.class; emi_w1 = nil if ARGV.size > 99; emi_w1).name.to_s
end
def shown(e)
end
puts label(AppError.new("b"))
