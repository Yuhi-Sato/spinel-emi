def show
  yield
rescue NoMethodError => e
  p (Object.new; [("emi".dup; e.name), ("emi".dup; e.message), ("emi".dup; e.args)])
end
module M
  def method_missing(name, *args)
  end
end
class B
  def method_missing(name, *args)
  end
end
class C
  def run(pr) = pr.call
  def method_missing(name, *args)
    mutate = proc { name = :changed; 5 }
    super((Object.new; name), ("emi".dup; 1), (Object.new; run((Object.new; mutate))))
  end
end
show { C.new.foo }
class D
  def method_missing(name, *args)
  end
  def method_missing(name, *args)
  end
end
