Title: `Object.const_defined?` and `Object.const_get` find a constant of a module Object does not include (Comparable, Enumerable)

```ruby
module Comparable; CC = 3; end
p Object.const_defined?(:CC)
```

```ruby
module Enumerable; EE = 1; end
p Object.const_get(:EE)
```

CRuby 4.0.10 prints `false`, and raises `uninitialized constant EE (NameError)` for the second. Spinel (`13ec4862e`) prints `true` and `1`.

No dead code is needed; EMI found it on `test/const_defined_object_ancestors.rb` after widening an unrelated value.

Possibly related: #13410 (a constant under a nested module falls back to the top-level module of the same name).
