def emi_y(v) = yield(v)
emi_y("emi") { |emi_v| emi_v } if ARGV.size > 99
def failed_spawn
  begin
  end
end
def failed_spawn_with_input
  begin
    emi_y(Process) { |emi_v| emi_v }.spawn("/this-command-does-not-exist-spinel", in: "/dev/null")
  rescue Errno::ENOENT
  end
  begin
  end
end
p failed_spawn_with_input
