Comment on #12994 (a bound builtin Method read from a boxed slot raises NoMethodError for `call`)

Another method that does this: `String#<<` passed through a parameter.

```ruby
def id(v) = v
s = +"abc"
id(s.method(:<<)).call("!")
p s
```

CRuby 4.0.10 prints `"abc!"`; Spinel `13ec4862e` raises `undefined method 'call' for an instance of Method (NoMethodError)`.
