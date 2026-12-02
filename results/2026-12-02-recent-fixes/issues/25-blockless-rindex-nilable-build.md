Title: Blockless `rindex` on an Array that may be nil: the C does not build

```ruby
a = [3, 1, 4]
p (b = a; b = nil if ARGV.size > 99; b).rindex
```

CRuby 4.0.10 (run with no arguments) prints `#<Enumerator: [3, 1, 4]:rindex>`. Spinel (`13ec4862e`, gcc 13.3.0):

```
error: incompatible type for argument 1 of 'sp_box_int'
```

`a.rindex` and `b = a; b = nil if ARGV.size > 99; p b.rindex` (the local outside the parentheses) build and are right.

Found by EMI (the dead `b = nil` widens `b`; seed `test/array_index_blockless_enum.rb`).
