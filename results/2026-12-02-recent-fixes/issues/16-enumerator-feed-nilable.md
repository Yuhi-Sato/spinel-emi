Title: `Enumerator#feed` on an Enumerator in a local that may be nil raises NoMethodError

```ruby
e = [1, 2].each
e = nil if ARGV.size > 99
e.feed(:x)
p :ok
```

CRuby 4.0.10 (run with no arguments) prints `:ok`. Spinel (`13ec4862e`):

```
undefined method 'feed' for an instance of Enumerator (NoMethodError)
```

Without the line `e = nil if ARGV.size > 99` (which never runs), Spinel prints `:ok`.

Found by EMI (the dead `e = nil` widens `e`).
