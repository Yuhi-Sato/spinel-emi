Title: `Enumerator::Yielder#yield` raises NoMethodError when the yielder is read back from an Array or a `( ...; y)` expression

```ruby
e = Enumerator.new do |y|
  z = [y, 1][0]
  z.yield(1)
end
p e.to_a
```

CRuby 4.0.10:

```
[1]
```

Spinel (`13ec4862e`):

```
undefined method 'yield' for an instance of Enumerator::Yielder (NoMethodError)
```

The same with no Array, the yielder as the value of a parenthesized expression:

```ruby
p Enumerator.new { |y| (nil; y).yield(1) }.to_a
```

CRuby prints `[1]`; Spinel raises the same NoMethodError. `z << 1` in the first program is right (`[1]`), and `y.yield(1)` on the block parameter itself is right.

Found by EMI: wrapping an operand in `(Object.new; y)` or reading it out of `[y, other][0]` does not change what the program does.
