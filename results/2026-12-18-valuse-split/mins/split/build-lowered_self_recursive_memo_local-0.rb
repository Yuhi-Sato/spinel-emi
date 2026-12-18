def walk(n, m, &b)
  walk_emi0(n - 1, m, &b) if n > 0
end
def walk_emi0(n, m, &b)
  walk(n - 1, m, &b) if n > 0
end
m = []
p walk(2, m) { |a| a << 1 }
