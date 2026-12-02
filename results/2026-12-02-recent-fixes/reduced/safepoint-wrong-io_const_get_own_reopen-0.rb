class Parent
  def self.inside
  end
end
module App
  def self.flag
  end
end
module Outer
  module Inner
    DEEP = 7
  end
end
p (Object.new; Outer.const_get((Object.new; "Inner::DEEP"), nil)), (Object.new; Outer.const_get((Object.new; "Inner::DEEP")))
