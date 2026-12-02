x = { k: +"x", j: 2.5 }[:k]
a = [1, 2, 3]
a.fill(x)
p [a, a[0].equal?(a[1])]
