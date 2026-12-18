module Inner1
  def self.append_features(base)
    [(super)]
    base.class_eval("class Inner; end")
  end
end
module Inner2
  def self.append_features(base)
    base.class_eval("class Inner2; include Inner1; end")
  end
end
class Top; include Inner2; end
p Top::Inner2, Top::Inner2.include?(Inner1), Top::Inner2::Inner
