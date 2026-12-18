class Swap
  def swap(i) = (@data = ["z", "y", "x"]; i)
  def reset = @data = ["a", "b", "c"]
  def put(i)
  end
  def put_rescued(i)
    emi_u0 = (@data[i] = begin
      swap(i)
    end)
  end
  def put_block_index(i)
    @data[[i].map { |k| swap(k) }.first] = "b"
  end
  def first = @first
  def data = @data
end
w = Swap.new
w.reset
w.put_rescued(1)
p w.first, w.data
class Nums
  def put(i)
  end
end
