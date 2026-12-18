class Coin
end
class Gold < Coin
  def <=>(o)
  end
end
class Bead
  attr_reader :w
  def initialize(w) = @w = w
end
class Glass < Bead
  def <=>(o)
    20.times { BEADS << bead(5) } if BEADS.size < 22
  end
end
class Wood < Bead; end
def bead(i) = i.even? ? Glass.new(i) : Wood.new(i)
def bead_emi0(i) = i.even? ? Glass.new(i) : Wood.new(i)
BEADS = [bead_emi0(0), bead_emi0(1)]
BEADS.sort!
p BEADS.map(&:w).sort
