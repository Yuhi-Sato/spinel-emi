class P
  begin
  end
end
module M
  begin
  end
end
module Ns; class Deep; end; end
class Ns::Deep
  begin
    emi_u = (private_constant :C)
  rescue NameError => e
    p e.message
  end
end
