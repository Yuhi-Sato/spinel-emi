class Target; end
class Other; end
def via(k, name, *args, &block) = k.public_send(name, *args, &block)
emi_u0 = ([Target, Other].each do |k|
  p(begin; via(k, :redefine_it, :early); rescue NoMethodError => e; e.class; end)
  class Module
    def redefine_it(method, &block) = (block ? "#{name}.#{method} with #{block.call}" : "#{name}.#{method} bare")
  end
end); p emi_u1 if ARGV.any?
[Target, Other].each do |k|
end
