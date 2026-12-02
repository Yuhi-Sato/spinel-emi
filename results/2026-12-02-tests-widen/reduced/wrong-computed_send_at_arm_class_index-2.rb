class Reg
  def self.[](k)
  end
end
class Tbl
  def self.[](k)
  end
end
class Bag
  def [](k)
  end
end
class Stamp
  def self.at(i)
  end
end
class Zone
  def at(i)
  end
end
class Scalar
  def initialize(value)
  end
  def calc(op, other)
  end
end
TABLE = { 0 => 3, 1 => Reg, 2 => Tbl, 3 => Stamp, 4 => Zone.new, 5 => "str" }
ops = [:+, :at, :[]]
6.times do |i|
  ops.each do |op|
    begin
      p Scalar.new(TABLE[i]).calc(op, Scalar.new(1)).value
    rescue NoMethodError, TypeError => e
    end
  end
end
