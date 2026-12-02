def emi_id(v) = v
emi_id("emi") if ARGV.size > 99
class ChunkKey
  def initialize(i)
  end
end
class SymKey
  def initialize(v)
  end
  def ==(other)
  end
end
class EvenClassPat
  def self.===(x)
  end
end
class EqPat
  def initialize(target)
  end
  def ==(other)
  end
end
p emi_id([1, 2, 3, 4, 5]).slice_after(EvenClassPat).to_a
class StrictKey
  def initialize(v)
  end
end
