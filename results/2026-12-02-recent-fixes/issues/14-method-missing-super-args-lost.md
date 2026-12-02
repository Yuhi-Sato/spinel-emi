Title: `super(name, arg)` in `method_missing` passes no arguments when the name is a parenthesized expression or an Array element

```ruby
class A
  def method_missing(n, *a) = super([n, 1][0], 1)
end
begin
  A.new.foo
rescue NoMethodError => e
  p e.args
end
```

CRuby 4.0.10:

```
[1]
```

Spinel (`13ec4862e`):

```
[]
```

The same with `super((nil; n), 1)` or `super((Object.new; n), (n = :changed))` (CRuby `[:changed]`). `super(n, 1)` is right (`[1]`).

Found by EMI: wrapping an operand in `(Object.new; x)` or reading it out of `[x, other][0]` does not change what the program does.
