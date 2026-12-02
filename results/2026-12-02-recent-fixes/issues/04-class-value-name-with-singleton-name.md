Title: `name` on a Class value raises NoMethodError when a program class defines its own `self.name`

```ruby
class Named
  def self.name = "named"
end
class AppError < StandardError; end
k = AppError
k = nil if ARGV.size > 99
p k.name
```

CRuby 4.0.10 (run with no arguments):

```
"AppError"
```

Spinel (`13ec4862e`):

```
undefined method 'name' for class AppError (NoMethodError)
```

Without `class Named`, Spinel prints `"AppError"`. Without the line `k = nil if ARGV.size > 99` (which never runs), it prints `"AppError"` too. docs/limitations.md says `.name` on a class value works.

Found by EMI (the dead `k = nil` widens `k`).
