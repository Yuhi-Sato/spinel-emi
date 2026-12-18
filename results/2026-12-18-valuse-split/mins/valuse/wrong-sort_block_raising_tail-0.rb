def t
  yield
rescue NoMethodError => e
end
t { p [3, 1].sort { |a, b| (a.nil_nope(b)).tap { } } }
