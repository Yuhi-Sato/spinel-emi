def ends_with(&body)
  r, w = IO.pipe
  pid = fork do
    body.call
  end
  w.close
  Process.wait(pid)
  out = r.read
  [out.empty? ? :quiet : (out.include?("Interrupt (Interrupt)") ? :interrupt_line : out.lines.first.chomp), $?.termsig && Signal.signame($?.termsig), $?.exitstatus]
end
p ends_with { trap("TERM") { raise SignalException, "TERM" }; [Process, 2.5][0].kill("TERM", Process.pid); sleep 2 }
