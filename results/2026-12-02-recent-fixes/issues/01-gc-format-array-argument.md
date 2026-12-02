Title: The Array argument of `String#%` is collected while the receiver is built, when the receiver is a `( ...; "fmt")` expression

`fmt % [args]` converts the Array literal to a poly Array before the receiver is evaluated, and the converted Array is a bare C argument. When the receiver expression allocates, a collection frees it, and `%` sees no arguments.

```ruby
p((Object.new; "%d") % [42])
```

CRuby and a plain Spinel run print `"42"`. With `SPINEL_GC_STRESS=2 SPINEL_GC_VERIFY=1`, Spinel prints:

```
too few arguments (ArgumentError)
```

The generated C (Spinel `13ec4862e`, gcc 13.3.0 on x86_64 Linux; gcc evaluates the arguments right to left):

```c
sp_IntArray *_t4 = sp_IntArray_new_cap(1);
_gcf.p[0] = SP_GC_ENTRY_PTR(_t4);
sp_IntArray_push(_t4, 42LL);
{ const char *_t1 = SP_STR_B(sp_str_format_polyarr(({ const char *_t2 = ({ sp_box_obj(sp_Object_new(), SP_BUILTIN_OBJECT);
((char *)_fzl_37b9b98c.d); }); if (!_t2) sp_nil_recv("%"); _t2; }), sp_typed_to_poly((void *)(_t4), SP_BUILTIN_INT_ARRAY))); ... }
```

`_t4` is a root, but the Array that `sp_typed_to_poly` makes from it is not; `sp_Object_new()` in the receiver runs after it.

What does and doesn't trigger it:

- Same failure: `(Object.new; "%10.3f") % [Float::INFINITY]`, `(Object.new; "%2$*1$d|") % [5, 42]`, `(Object.new; "Known: %s") % [list.join(", ")]`.
- Right: the format string in a local (`x = (Object.new; "%d"); p x % [42]`), a receiver that does not allocate (`"%d" % [42]`, `["%d", 1][0] % [42]`), the allocation in the argument instead (`"%d" % [(Object.new; 42)]`, `"%d" % (Object.new; [42])`).

#13389 is the other direction (a receiver that a call answers is collected while an interpolated argument is built).

Found by EMI: `(Object.new; x)` around an operand does not change what the program does, and the mutant must print the same under GC stress.
