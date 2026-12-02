Title: A Struct class assigned to a constant from `[Struct.new(...), nil][0]` has no name in `inspect`

```ruby
Pair = [Struct.new(:a, :b), nil][0]
p Pair.new(1, 2)
```

CRuby 4.0.10:

```
#<struct Pair a=1, b=2>
```

Spinel (`13ec4862e`):

```
#<struct a=1, b=2>
```

`Pair = Struct.new(:a, :b)` is right. Closed #12993 was the same for a local that may hold another value (`name` answered `"#<Class:...>"`).

Found by EMI: reading a value out of `[v, other][0]` does not change what the program does.
