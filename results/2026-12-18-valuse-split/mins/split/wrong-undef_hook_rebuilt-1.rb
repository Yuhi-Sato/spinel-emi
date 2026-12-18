class Ordered
  def first = 1
  def second = 2
  def read
  end
def read_emi0
    p second
  rescue NameError => e
  end
end
class Ordered
  undef first, second
end
Ordered.new.read_emi0
