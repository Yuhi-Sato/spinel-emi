$n = 0
def e = ($n += 1; ENV)
e.each { |k, v| (r << v if k == "SPX_W").tap { } }
