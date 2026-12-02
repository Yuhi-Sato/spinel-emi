def emi_y(v) = yield(v)
emi_y("emi") { |emi_v| emi_v } if ARGV.size > 99
system("exit 3")
p emi_y(Process) { |emi_v| emi_v }.last_status.exitstatus
