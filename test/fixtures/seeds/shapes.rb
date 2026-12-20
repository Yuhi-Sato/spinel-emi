class Shape
  def initialize(name, sides)
    @name = name
    @sides = sides
  end

  def describe
    if @sides > 100
      "#{@name} is round"
    else
      "#{@name} has #{@sides} sides"
    end
  end

  def area(scale)
    return 0 if scale.nil?
    @sides * scale
  end
end

def total(shapes)
  shapes.map { |s| s.area(2) }.sum
end

shapes = [Shape.new("tri", 3), Shape.new("sq", 4)]
shapes.each { |s| puts s.describe }
puts total(shapes)
