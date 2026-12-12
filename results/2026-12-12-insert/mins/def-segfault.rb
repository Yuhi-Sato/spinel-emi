def t
  yield.inspect
rescue => e
end
puts t { Rational(1, 1..2) }
puts t { case ARGV.size when 99 then def t() = Struct.new(:a).new(1) end; Rational(2.5, :a) }
puts t { Rational(:a, 1, exception: false) }
