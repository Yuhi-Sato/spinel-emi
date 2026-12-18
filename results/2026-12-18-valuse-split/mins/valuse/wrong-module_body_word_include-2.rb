module M
  def q = :q
  def self.hide_q = (private :q; nil)
end
module E
  def e = :e
  def self.hide_e = (private :e; nil)
end
module N
  def n = :n
  def self.hide_n = ($emi_u0 = (protected :n); nil)
  def self.show_n = (public :n; nil)
end
module MN; include N; end
class KN; include MN; end
def chk(t)
  p [(KN.new.n rescue $!.class), MN.protected_method_defined?(:n), N.public_method_defined?(:n)]
end
chk(:before); M.hide_q; E.hide_e; N.hide_n; chk(:after); N.show_n; chk(:shown)
