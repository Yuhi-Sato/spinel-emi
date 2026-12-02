def emi_id(v) = v
Point = Data.define(:x, :y)
class Child < Point
  def initialize(x:, y: 1, **rest)
  end
end
class Explicit < Point
  def initialize(x:, y: 1)
  end
end
Pair = Struct.new(:x, emi_id(:y), keyword_init: true)
class PairChild < Pair
  def initialize(**kw)
  end
end
def try(label)
  r = yield
  p [label, :accepted, r.to_h]
end
try(:explicit_kw)   { PairChild.new(y: 5) }
