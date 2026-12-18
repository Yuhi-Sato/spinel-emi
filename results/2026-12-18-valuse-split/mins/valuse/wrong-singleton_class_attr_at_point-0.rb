class Foo
  self.singleton_class.attr_reader "x"
end
module M
end
class Sub < Foo
  emi_u0 = (@x = 9); emi_u0.inspect if ARGV.any?
end
p Sub.x, Foo.x
