Title: A Kernel module function sent to a `Kernel` value that may be nil: `public_send(:Array, x)` raises "private method", `send(:Array, x)` answers nil

```ruby
k = Kernel
k = nil if ARGV.size > 99
p k.public_send(:Array, nil)
p k.send(:Array, nil)
```

CRuby 4.0.10 (run with no arguments):

```
[]
[]
```

Spinel (`13ec4862e`), the first line:

```
private method 'Array' called for module Kernel (NoMethodError)
```

and with the first `p` removed, the second prints `nil`.

`Kernel.Array(nil)` is public on the module (a module function), so both answer `[]`. Without the line `k = nil if ARGV.size > 99` (which never runs) Spinel is right. `k.Integer("18")` and `k.raise "x"` on the same `k` are right.

Found by EMI (the dead `k = nil` widens `k`).
