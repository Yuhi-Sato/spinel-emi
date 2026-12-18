s = 0
100.times { |k| s += (0...50).inject([]) { |acc, i| emi_u0 = (acc << i * k if i.odd?); emi_u0.inspect if ARGV.any?; acc }.sum }
