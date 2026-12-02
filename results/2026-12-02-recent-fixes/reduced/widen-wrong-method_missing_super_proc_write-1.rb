def show
  yield
rescue NoMethodError => e
  p [e.name, e.message, e.args]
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
  def method_missing(name, *args)
  end
end
class D
  def method_missing(name, *args)
  end
end
class E
  def method_missing(name, *args)
  end
end
show { { k: E, j: [] }[:k].new.foo }
class F
  def method_missing(name, *args)
  end
end
class G
  def method_missing(name, *args)
    super(name, mutate.call, &mutate)
  end
end
