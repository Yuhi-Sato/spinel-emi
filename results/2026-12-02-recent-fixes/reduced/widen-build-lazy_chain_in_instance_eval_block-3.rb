class Box
  def run
  end
  def n = 2
  def go
    [Box.new.instance_eval { lz.to_a },
     lz.first(n)]
  end
  def go2
  end
end
class CMaker
  @k = 3
  def self.n = 2
  def self.go
    lz = (1..3).lazy.map { |i| i * @k }
    [Box.new.instance_eval { lz.to_a },
     [Box, []][0].new.instance_exec { lz.first(n) },
     lz.first(n)]
  end
  def self.go2
  end
end
p CMaker.go
