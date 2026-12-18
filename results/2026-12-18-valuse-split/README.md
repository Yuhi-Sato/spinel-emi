# valuse and split on 3,000 seeds (2026-12-18)

Spinel master `b76a07a32d1c5e79a3c4382cc7f9de87cc256501` (2026-12-18), built with `make deps && make`
(gcc 13.3.0). CRuby 4.0.10, prism 1.9.0. Seeds: Spinel's own `test/*.rb`, shuffled with `--seed 3`, first 3,000.

```sh
ruby mutators/valuse.rb --limit 3000 --mutants 3 --jobs 4 --seed 3 --decl keep --out out/valuse   # before --decl existed
ruby mutators/split.rb  --limit 3000 --mutants 3 --jobs 4 --seed 3 --out out/split
ruby mutators/valuse.rb --limit 3000 --mutants 3 --jobs 3 --seed 3 --out out/valuse-skip          # --decl skip (default)
ruby tools/reduce.rb out/{valuse,split}/{wrong,build}/...   # one case per seed, 48 cases
```

| Run | ok | wrong | build | other |
|---|---|---|---|---|
| valuse (declarations kept) | 7,831 | 151 | 16 | refused 197, mut_bad 539, no_mutant 47 |
| valuse `--decl skip` | 7,999 | 27 | 20 | refused 143, mut_bad 538, no_mutant 54 |
| split | 3,269 | 11 | 10 | refused 20, mut_bad 184, no_mutant 5,287 |

All three runs also counted seed_mismatch 12, seed_nobuild 2, seed_ruby_mismatch 59 (seeds that fail unmutated).
Each run directory holds `summary.tsv`, `seeds.tsv` and `triage.txt`; `mins/` holds what `tools/reduce.rb` wrote.
Case directories are not kept here.

## valuse: declarations used as values

118 of valuse's 151 wrong cases were one thing: a class-body declaration whose value the mutant uses
(`emi_u = (include M)`, `(prepend M).tap { }`, `[(define_method(:m) { })]`). Spinel raises
NotImplementedError for `include` (88), `prepend` (18) and `define_method` (12) there. A few more declarations
are dropped without a word when their value is used, and the program answers wrong:

- `emi_u = (attr_accessor :label)`: the accessor is not defined (`reader_over_inherited_def`)
- `[(attr_writer :wtag)]` in a module: the writer is missing (`builtin_mixin_ivars`)
- `emi_u = (private_constant :C)` raises NoMethodError for `private_constant` (`const_visibility_missing_name_error`)
- `$emi_u0 = (protected :n)` in a method: the visibility does not change (`module_body_word_include`)
- `emi_u = (private :a1)` in `class Object` raises NameError (`object_reopen_vis_main_def`)
- `[(private def kq = 3)]` in Kernel (`kernel_reopen_method_defined_inherited`)

`valuse.rb` now leaves calls on self of these names alone (`--decl skip`, the default); `--decl keep` brings them
back. With it, wrong falls from 151 to 27 on the same seeds.

## Candidates, reduced

Each was reduced with `tools/reduce.rb` and run again by hand; "plain" means the program still fails with the
mutation taken out, so the bug is in master without any EMI edit.

### valuse, wrong answer

| min | What |
|---|---|
| `wrong-block_arg_paren_sequence_proc-2` | `&(proc { \|kv, m\| m << kv }).tap { }` to `each_with_object`: CRuby `[[:a, 1]]`, Spinel `[0]` |
| `wrong-index_store_stmt_receiver_first-0`, `_poly-2` | `x = (@data[i] = begin; @data = other; "r"; end)` stores into the new `@data`; CRuby stores into the receiver read first. Right as a statement |
| `wrong-lazy_crosses_variable_and_method-1` | `def lz; x = [1, 2, 3].lazy; end; lz.first`: Spinel returns nil (the same chain in an ivar is refused) |
| `wrong-promote_rational_step_computed-1` | `($g = (1r / 2)).step(2, 1r / 2)`: NoMethodError `step` for Rational |
| `wrong-sort_block_raising_tail-0` | `sort { \|a, b\| a.nil_nope(b).tap { } }`: the NoMethodError is lost, Spinel prints `[1, 3]` |
| `wrong-singleton_class_attr_at_point-0`, `class_body_self_call_private_attr-2` | `x = (@x = 9)` in a class body: the class's ivar stays nil |
| `wrong-sg_reader_object_after_respond_to-1` | `(@r = Reporter.new).tap { }` in a module body: the ivar stays nil |
| `wrong-bigint_nullable_not_override-2` | the value of an `if` whose arms assign nil, 0 then a Bignum: `!choose(n)` wrong |
| `wrong-boxed_nil_into_typed_slot-0` | `x = (@a, @b = [@v, :s][0], @v)` with `@v` nil: TypeError |
| `wrong-nilable_int_bitop_condition-0` | `(x = (n & 1)) ? ...` with `n` nil: TypeError, CRuby false |
| `wrong-defined_const_path_scope_call_on_constant-0` | `defined?(P.bad::B)` where `bad` is `x = raise("x")`: the raise escapes |
| `wrong-feature_hook_class_eval_nesting-2` | `[(super)]` in `append_features` |
| `wrong-send_splat_cond_module_method-2`, `struct_block_included_hook-0` | the value of an `each` / `Struct.new` block call used: the block's effects change |

### valuse, C does not compile

`block_local_fresh_in_yield_value` (`sp_IntArray_push`), `builtin_new_chain_at_call`, `builtin_path_beside_nested_namesake_write`
(`invalid initializer`), `builtin_private_method_call_on_value`, `exc_reopen_unbuilt_exception_initialize`
(`unknown type name 'sp_LoadError'`), `inject_empty_seed_typed` and `int_pow_negative_bignum` (`sp_oint_of`),
`range_each_index_no_method` (`invalid initializer`), `when_splat_rational_complex` (`sp_int == sp_Rational`).
`env_through_method_answer`'s reduced program crashes the compiler (segfault).

### split

| min | What | plain |
|---|---|---|
| `build-lowered_self_recursive_memo_local-0` | two mutually recursive methods with `&b`: `implicit declaration of function 'sp_walk_emi0'` | no |
| `build-poly_call_block_self-0` | `'_cell___anon_block' undeclared` | no |
| `build-poly_instance_exec_own_exception_self-1` | a user `instance_exec(v) = yield(v)` called with a block reading `self`: `'self' undeclared` | yes |
| `build-rfind_poly_receiver-1` | `const char *` from `sp_RbVal` | yes |
| `build-yield_accumulator_block_breaks-0` | `s << yield(1)` with `break 5` in the block | yes |
| `wrong-iterator_splat_on_a_class_or_array_receiver-0` | `r.method(:select).call(*a)` on a class with `def self.select` | yes |
| `wrong-send_boxed_merge_arm_type-2` | `o.send(:merge, *a)` with three Hashes: NoMethodError `merge` | yes |
| `wrong-step_boxed_float_bound-0` | `1.step(Float::INFINITY, 2)` yields Floats; CRuby yields Integers | yes |
| `wrong-nil_receiver_integer_argument_converted_after-1` | `nil.slice(stop(at))`: TypeError for the argument before NoMethodError for the receiver | no |
| `wrong-undef_hook_rebuilt-1` | after `undef first, second` in a reopening, the copy `read_emi0` still calls `second` (Spinel prints 2, CRuby raises NameError) | no |
| `wrong-base_slot_subclass_cmp_writes-0` | a `<=>` that appends to the Array being sorted | yes, needs a look |

Left out: `native_string_display` and `root_private_word_io` reduced to programs that print an object address
(differs between any two runs), and `class_header_after_builder_through_call` reduced into an unrelated NameError.

## Not done

- No check against open or closed matz/spinel issues yet, so some of these may be known.
- Nothing was filed.
