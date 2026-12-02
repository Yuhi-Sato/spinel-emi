Title: `send(:Integer, "18")` on an Integer read out of a mixed Array raises "private method 'Integer' called"

```ruby
p [5, :x][0].send(:Integer, "18")
```

CRuby 4.0.10:

```
18
```

Spinel (`13ec4862e`):

```
private method 'Integer' called for an instance of Integer (NoMethodError)
```

`send` calls private methods. `5.send(:Integer, "18")` is right (`18`).

Found by EMI: reading a value out of `[v, other][0]` does not change what the program does.
