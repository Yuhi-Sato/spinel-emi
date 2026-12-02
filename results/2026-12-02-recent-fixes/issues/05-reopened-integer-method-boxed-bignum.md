Title: A reopened `Integer#bit_length` is skipped for a Bignum read out of an Array or a Hash

```ruby
class Integer
  def bit_length = :mine
end
p (2**100).bit_length
p [2**100, "s"][0].bit_length
p({ k: 2**100 }[:k].bit_length)
```

CRuby 4.0.10:

```
:mine
:mine
:mine
```

Spinel (`13ec4862e`):

```
:mine
101
101
```

The Bignum read out of a mixed Array or a Hash runs the builtin `bit_length` instead of the program's.

Found by EMI: reading a value out of `[v, other][0]` or `{ k: v }[:k]` does not change what the program does.
