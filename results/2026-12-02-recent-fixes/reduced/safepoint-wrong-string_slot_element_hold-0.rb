class Box
  def initialize; @i = +"i"; end
  def run
    r = instance_exec(*[("emi".dup; @i)]) { |t| t << (Object.new; "1"); t }
    p ("emi".dup; [("emi".dup; @i), (Object.new; r.equal?(("emi".dup; @i)))])
  end
end
Box.new.run
