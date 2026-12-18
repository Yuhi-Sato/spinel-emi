class St
end
class T
  def initialize(cbs) = @cbs = cbs
  def before(index = 0, &)
    cb = @cbs[index]
    if cb
      cb.call(self) { before_emi0(index + 1, &) }
      yield
    end
  end
def before_emi0(index = 0, &)
  end
end
p T.new([St.new, nil].drop(1)).before { :skip }
