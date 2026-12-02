Title: `1 + (x; throw(:z, 3))` inside `catch`: the C does not build

```ruby
p catch(:z) { 1 + (nil; throw(:z, 3)) }
```

CRuby 4.0.10 prints `3`. Spinel (`13ec4862e`, gcc 13.3.0):

```
error: incompatible types when initializing type 'sp_int' {aka 'long int'} using type 'sp_RbVal'
```

`p catch(:z) { 1 + throw(:z, 3) }` (no parenthesized expression) builds and prints `3`. `(Object.new; throw(:z, 3))` fails the same way.

Found by EMI: `(Object.new; x)` around an operand does not change what the program does.
