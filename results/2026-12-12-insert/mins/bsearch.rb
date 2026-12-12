enumerator = [0, 1, 3, 4].bsearch
p enumerator.each { |value| unless ARGV.size < 100 then break method(:puts) end; value >= 2 }
