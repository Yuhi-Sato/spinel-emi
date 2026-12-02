Title: `frozen?` on a Class or Module read out of an Array answers true

```ruby
p [String, []][0].frozen?
p [Integer, 1][0].frozen?, [Comparable, 1][0].frozen?
```

CRuby 4.0.10:

```
false
false
false
```

Spinel (`13ec4862e`):

```
true
true
true
```

`[:sym, 1][0].frozen?` is right (`true`).

Found by EMI: reading a value out of `[v, other][0]` does not change what the program does (seed `test/issue_3101.rb`).
