Comment on #12994 (a bound builtin Method read from a boxed slot raises NoMethodError for `call`)

Another method that does this: `String#<<` passed through a parameter.

```ruby
def id(v) = v
s = +"abc"
id(s.method(:<<)).call("!")
p s
```

CRuby 4.0.10 prints `"abc!"`; Spinel `13ec4862e` raises `undefined method 'call' for an instance of Method (NoMethodError)`.

The same with `each(&method(:attr_accessor))` in a class body over a list read out of an Array:

```ruby
class Core
  [%i(a b), 1][0].each(&method(:attr_accessor))
end
p Core.public_method_defined?(:a=)
```

CRuby prints `true`; Spinel raises `undefined method 'call' for an instance of Method (NoMethodError)`. `%i(a b).each(&method(:attr_accessor))` is right.
