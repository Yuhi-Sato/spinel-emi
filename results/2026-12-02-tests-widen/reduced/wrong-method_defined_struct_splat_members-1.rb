MEMS = [:mem, :other]
REV = %i[x y].freeze
S3 = (emi_w0 = Struct.new(*REV.reverse); emi_w0 = nil if ARGV.size > 99; emi_w0)
unless S3.method_defined?(:y)
  class S3; def y = :replaced; end
end
p S3.new(1, 2).y
S6 = Struct.new(:first, *MEMS, keyword_init: true)
unless S6.public_method_defined?(:mem)
end
