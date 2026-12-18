def g
  s = +""
  s << yield(1)
end
p g { |x| break 5 }
