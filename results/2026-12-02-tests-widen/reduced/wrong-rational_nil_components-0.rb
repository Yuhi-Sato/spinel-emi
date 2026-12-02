def emi_id(v) = v
[1, "bad", 1r, 1.0].each do |v|
  begin
  end
end
begin
  Rational(2**emi_id(70), nil)
rescue => e
  p [e.class, e.message]
end
begin
end
