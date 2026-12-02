module BegM; def source = 1; end
begin
end
n = 0
(Object.new; [(Object.new; 1), (Object.new; 2)]).each { z = [(class EachK; include BegM; end; n += 1)] }
p (Object.new; [("emi".dup; (Object.new; EachK.new).source), ("emi".dup; n)])
