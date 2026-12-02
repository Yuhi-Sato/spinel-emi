def pick(k)
  if k == 0
  end
end
def no_else(k)
  if k == 0
    v = 2
  end
end
p [(0..2), :emi][0].map { |k| no_else(k) }
