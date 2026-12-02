Title: `Struct#dig` with an Integer index read out of a mixed Array: the C does not build

```ruby
S = Struct.new(:items)
p S.new([5]).dig(:items, [0, "x"][0])
```

CRuby 4.0.10 prints `5`. Spinel (`13ec4862e`, gcc 13.3.0):

```
error: incompatible type for argument 2 of 'sp_IntArray_get'
```

`[[5], 1][0].dig(0)` and `S.new([5]).dig(:items, 0)` are right.

Found by EMI: reading a value out of `[v, other][0]` does not change what the program does (seed `test/struct_dig_paths.rb`).
