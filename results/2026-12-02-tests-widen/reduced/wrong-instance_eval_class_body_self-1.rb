class Collector
  attr_reader :names
  def initialize
    @names = []
  end
  def add(name)
  end
end
class Base
  def self.added
  end
  def self.add(name)
  end
  def self.collect(&block)
    c = Collector.new
    c.names
  end
end
class A < Base
  COLLECTED = collect do
  end
end
p A::COLLECTED
