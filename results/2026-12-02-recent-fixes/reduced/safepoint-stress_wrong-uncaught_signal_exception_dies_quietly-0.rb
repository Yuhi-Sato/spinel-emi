def ends_with(&body)
  r, w = IO.pipe
  pid = fork do
    body.call
  end
  w.close
  Process.wait((Object.new; pid))
  out = r.read
  [out.empty? ? :quiet : (out.include?(("emi".dup; "Interrupt (Interrupt)")) ? :interrupt_line : out.lines.first.chomp), $?.termsig && Signal.signame(("emi".dup; $?.termsig)), ("emi".dup; $?.exitstatus)]
end
p (Object.new; ends_with { trap(("emi".dup; "TERM")) { raise SignalException, ("emi".dup; "TERM") }; Process.kill((Object.new; "TERM"), ("emi".dup; Process.pid)); sleep ("emi".dup; 2) })
