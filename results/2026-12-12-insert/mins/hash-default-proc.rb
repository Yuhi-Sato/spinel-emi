h = Hash.new { 'Paris' }
x = (h.default_proc = nil)
p x
s = {'a' => 1}
case ARGV.size when 99 then h = nil end; p s['z']
