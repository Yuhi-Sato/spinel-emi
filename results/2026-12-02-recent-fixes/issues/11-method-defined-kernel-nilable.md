Title: `Kernel.private_method_defined?(name)` with a name that may be nil, and `method_defined?` on a `Kernel` value that may be nil, answer false for a method a `module Kernel` reopening defines

```ruby
module Kernel
  def krv = 1
  private :krv
end
n = "krv"
n = nil if ARGV.size > 99
p Kernel.private_method_defined?(n)
```

```ruby
module Kernel
  protected def kp = :kp
end
k = Kernel
k = nil if ARGV.size > 99
p k.method_defined?(:kp)
```

CRuby 4.0.10 (run with no arguments) prints `true` for each. Spinel (`13ec4862e`) prints `false` for each.

`Kernel.private_method_defined?(:krv)` and `Kernel.private_method_defined?("krv")` with literal names are right (`true`). Without the line that never runs, both programs are right.

Found by EMI (the dead `= nil` widens the local).
