Title: The compiler segfaults on `class A` when `A` was assigned `id(1).class`

```ruby
def id(v) = v
A = id(1).class
class A
end
p :ok
```

CRuby 4.0.10 prints `:ok` (`A` is Integer, and `class A` reopens it). Spinel (`13ec4862e`) dies of SIGSEGV while compiling (exit status 139).

`A = 1.class` and `A = [1, 2].first.class` followed by `class A; end` compile and print `:ok`.

Found by EMI: passing a value through an identity method does not change what the program does (seed `test/const_aliased_class_reopen_include.rb`).
