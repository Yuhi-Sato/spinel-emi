def a1; end
class Object; emi_u = (private :a1); end
p Object.public_method_defined?(:a4, false), Object.private_method_defined?(:a4, false)
