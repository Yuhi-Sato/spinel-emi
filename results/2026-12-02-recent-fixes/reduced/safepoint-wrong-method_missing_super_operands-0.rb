class A
  def method_missing(name, *args)
    super((Object.new; name), (name = :changed))
  end
end
begin; A.new.foo; rescue NoMethodError => e; p (Object.new; [("emi".dup; e.class), ("emi".dup; e.name), (Object.new; e.message), (Object.new; e.args)]); end
class B
  def method_missing(name, *args)
  end
end
class Hs < Hash
end
