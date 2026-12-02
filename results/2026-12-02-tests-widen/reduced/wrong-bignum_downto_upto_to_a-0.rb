big = 2 ** 100
p big.upto({ k: big + 2, j: [] }[:k]).to_a
