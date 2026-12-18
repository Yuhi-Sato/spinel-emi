def t
  [(r = yield)]
rescue => e
end
t { a.method(:initialize).call([7]) }
t { (1..2).method(:initialize).call(1, 3) }
