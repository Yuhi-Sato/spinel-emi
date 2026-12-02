Title: `clone` skips the program's `initialize_clone` for an instance made by `new` on a Class value

```ruby
class Doc
  attr_reader :log
  def initialize_clone(o, freeze: nil) = (@log = ["clone"])
end
p [Doc, 1][0].new.clone.log
```

CRuby 4.0.10:

```
["clone"]
```

Spinel (`13ec4862e`):

```
nil
```

`Doc.new.clone.log` is right (`["clone"]`).

Found by EMI: reading a value out of `[v, other][0]` does not change what the program does.

Closed #13158 (`dup` and `clone` never called `initialize_dup` / `initialize_clone`) fixed the constant receiver; a Class value is not reached. Closed #13055 was `dup` of a Data instance made through a class value.
