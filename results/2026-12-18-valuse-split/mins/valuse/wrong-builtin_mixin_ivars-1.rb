module IntAttrs
  [(attr_writer :wtag)]
end
class Integer; include IntAttrs; end
begin
  3.wtag = 1
rescue FrozenError => e
  p e.class
end
module StrAttrs
end
