class Tables
  class << self
  end
  class << self
  end
end
class Writer
  class << self
  end
end
class Reader
  [(@tbl = [6])]
  class << self
    attr_reader :tbl
  end
  p self.tbl
end
