def try
  yield
rescue NoMethodError => e
end
try { (p (1..3).each_index).tap { } }
