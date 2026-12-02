Title: `Struct.new` with a member name that is not a literal: `new` raises "struct size differs", and `keyword_init:` rejects the member

```ruby
P = Struct.new([:x, 1][0], :y)
p P.new(3, 4).to_a
```

CRuby 4.0.10:

```
[3, 4]
```

Spinel (`13ec4862e`):

```
struct size differs (ArgumentError)
```

The same with the name in a local that may be nil (`m = :x; m = nil if ARGV.size > 99; P = Struct.new(m, :y)`). With `keyword_init: true`:

```ruby
S = Struct.new(:x, [:y, 1][0], keyword_init: true)
p S.new(y: 5).to_h
```

CRuby prints `{x: nil, y: 5}`; Spinel raises `unknown keywords: y (ArgumentError)`.

Found by EMI: reading a value out of `[v, other][0]` does not change what the program does.

Closed #11342 was `Struct.new(*names, keyword_init: true)` with names built at run time; this is a single name read out of an Array.

`Data.define` does the same: with `n = [:x, 1][0]; P = Data.define(n, :y)`, `P.new(1)` answers `#<data P y=1>` where CRuby raises ArgumentError (missing keyword `x`).
