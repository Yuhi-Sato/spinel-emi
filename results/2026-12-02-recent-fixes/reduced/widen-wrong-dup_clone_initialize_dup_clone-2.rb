class Doc
  attr_reader :log
  def initialize_dup(other)
  end
  def initialize_clone(other, freeze: nil)
    @log = ["clone"]
  end
end
p [Doc, "emi"][0].new.clone.log
