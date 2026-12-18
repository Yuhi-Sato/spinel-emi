class Swap
  def initialize = @data = ["a", 1, "c"]
  def swap(i) = (@data = ["z", 2, "x"]; i)
  def put(i)
  end
  def put_value(i)
  end
  def put_rescued(i)
    [(@data[i] = begin
      swap(i)
      "r"
    end)]
  end
  def show = p(@first, @data)
end
s = Swap.new
s.put_rescued(1)
s.show
