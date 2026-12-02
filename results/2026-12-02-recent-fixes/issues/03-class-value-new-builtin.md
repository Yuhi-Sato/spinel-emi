Title: `new` on `Random`, `BasicObject` or `Thread::SizedQueue` held in a Class value raises NoMethodError

docs/limitations.md says of a value that holds a class: "`.new`, `.name`, `::CONST` on a class value all work". For these three builtin classes `new` raises:

```ruby
p [Random, 1][0].new(1).class
```

```ruby
p [BasicObject, 1][0].new.__id__.is_a?(Integer)
```

```ruby
p [Thread::SizedQueue, 1][0].new(1).max
```

CRuby 4.0.10 prints `Random`, `true` and `1`. Spinel (`13ec4862e`), each program on its own:

```
undefined method 'new' for class Random (NoMethodError)
undefined method 'new' for class BasicObject (NoMethodError)
undefined method 'new' for class Thread::SizedQueue (NoMethodError)
```

The same through a parameter (`def id(v) = v; p id(Random).new(1).class`). `[Object, 1][0].new` and `[String, 1][0].new("a")` are right.

Found by EMI: passing a value through `[v, other][0]` or an identity method does not change what the program does.
