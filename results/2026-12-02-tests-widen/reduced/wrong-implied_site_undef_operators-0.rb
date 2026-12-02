def emi_y(v) = yield(v)
class K
  include Comparable
end
class L < K
  undef_method :<=>
end
begin
  p(L.new < emi_y(K) { |emi_v| emi_v }.new)
rescue NoMethodError => e
end
class R1
end
class R2 < R1
  case 1
  when R2.new then puts "R2"
  end
end
class CA
end
class CB < CA
end
begin
  puts "#{CB.new}"
end
