Title: `map` on a `lazy.with_index` of Strings held in a local that may be nil: the C does not build

```ruby
u = +"w"
e = [u].lazy.with_index
e = nil if ARGV.size > 99
p e.map { |x, i| x << i.to_s }.to_a
```

CRuby 4.0.10 (run with no arguments) prints `["w0"]`. Spinel (`13ec4862e`, gcc 13.3.0):

```
error: incompatible types when assigning to type 'sp_StrArray *' from type 'sp_RbVal'
error: incompatible types when assigning to type 'sp_RbVal' from type 'sp_StrArray *'
```

Without the line `e = nil if ARGV.size > 99` (which never runs), Spinel prints `["w0"]`.

Found by EMI (the dead `e = nil` widens `e`).
