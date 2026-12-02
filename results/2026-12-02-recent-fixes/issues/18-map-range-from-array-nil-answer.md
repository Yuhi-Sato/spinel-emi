Title: `map` over a Range read out of an Array raises TypeError when the block answers nil

```ruby
def f(k) = (v = 2 if k == 0; v)
p [(0..2), 1][0].map { |k| f(k) }
```

CRuby 4.0.10:

```
[2, nil, nil]
```

Spinel (`13ec4862e`):

```
no implicit conversion from nil to integer (TypeError)
```

`(0..2).map { |k| f(k) }` is right.

Found by EMI: reading a value out of `[v, other][0]` does not change what the program does.

Closed #13059 was `Range#step` on a Range held in a local that may also hold another value.
