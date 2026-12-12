e002 = (1..3).each
r002 = loop { while ARGV.size > 99 do raise "x"; break end; e002.next }
p r002
