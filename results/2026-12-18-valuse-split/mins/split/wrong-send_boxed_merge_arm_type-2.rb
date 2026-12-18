def plain(o, m, *a) = o.send(m, *a)
p plain({x: 1}, :merge, {x: 2}, {y: 3}, {x: 4})
