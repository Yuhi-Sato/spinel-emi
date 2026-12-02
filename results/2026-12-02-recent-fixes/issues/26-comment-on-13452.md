Comment on #13452 (`new` on a builtin class held in a Class value raises NoMethodError)

Two more classes:

```ruby
p [Struct, 1][0].new(:a).new(1).a
```

```ruby
p [Enumerator, 1][0].new { |y| y << 1 }.to_a
```

CRuby 4.0.10 prints `1` and `[1]`; Spinel `13ec4862e` raises `undefined method 'new' for class Struct (NoMethodError)` and `undefined method 'new' for class Enumerator (NoMethodError)`. EMI on Spinel's own tests (`test/data_with_nil_member.rb`, `test/struct_member_block_param_store.rb`, `test/enumerator_each_two_params_scalar_step.rb`, ...) hits the Struct one most often.
