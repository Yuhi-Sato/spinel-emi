Title: `Symbol#<=>` with a Symbol read out of a mixed Array answers nil

```ruby
p(:abc <=> [:abd, "x"][0])
```

CRuby 4.0.10 prints `-1`. Spinel (`13ec4862e`) prints `nil`.

`:abc <=> :abd` is right, and so is a boxed receiver (`[:a, 1][0] <=> :b`).

Found by EMI: reading a value out of `[v, other][0]` does not change what the program does (seed `test/symbol_embedded_nul.rb`).
