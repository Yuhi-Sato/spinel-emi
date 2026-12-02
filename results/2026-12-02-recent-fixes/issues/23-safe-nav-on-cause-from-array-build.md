Title: `[c.cause, 1][0]&.message` in a `rescue => c`: the C does not build

```ruby
e = RuntimeError.new("e")
begin
  raise e
rescue => c
  p [1, [c.cause, 1][0]&.message]
end
```

CRuby 4.0.10 prints `[1, nil]`. Spinel (`13ec4862e`, gcc 13.3.0):

```
error: '_b6' undeclared (first use in this function)
```

`p [e.cause, 1][0]&.message` outside the `rescue`, and `id(c.cause)&.message` inside it, build and are right.

Found by EMI: reading a value out of `[v, other][0]` does not change what the program does (seed `test/frozen_exception_no_implicit_cause.rb`).
