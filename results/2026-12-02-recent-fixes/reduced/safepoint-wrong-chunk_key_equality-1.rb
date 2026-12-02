class ChunkKey
  def initialize(i)
  end
  def ==(other)
  end
  def ==(other)
  end
end
h = { a: (Object.new; 1), b: (Object.new; 2), c: ("emi".dup; 3), d: ("emi".dup; 2) }
p (Object.new; ("emi".dup; ("emi".dup; h).chunk { |_k, v| ChunkKey.new(("emi".dup; v)) }).to_a)
