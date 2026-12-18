class Reporter
  def initialize(tag) = @tag = tag
  def tag = @tag
end
module Support
  (@r = Reporter.new("errors")).tap { }
  class << self; attr_accessor :r; end
  def self.report = r.tag
  def self.explicit = self.r.tag
end
p Support.report, Support.explicit
