class Pairs
  include Enumerable
  def each
  end
end
p({ k: Pairs.new, j: nil }[:k].to_h)
class Ones
  def each
  end
end
