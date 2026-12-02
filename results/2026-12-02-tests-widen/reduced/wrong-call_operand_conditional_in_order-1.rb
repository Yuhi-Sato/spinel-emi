def emi_id(v) = v
class Reader
  def initialize(values)
    @values = values
    @at = 0
  end
  def int
    value = @values[@at]
  end
end
Pair = Struct.new(:left, emi_id(:right))
class Record
  def self.read(reader)
  end
end
r = Reader.new((1..20).to_a)
p Pair.new(r.int, r.int.even? ? r.int : 0)
