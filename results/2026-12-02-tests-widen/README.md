# widen on Spinel's own tests (2026-12-02)

Spinel `13ec4862e` built with CRuby 4.0.10, CRuby 4.0.10 as the reference, mutators from this repository.

```sh
ruby mutators/widen.rb --limit 400 --mutants 3 --path mix --jobs 3 --seed 2 --out out/tests-widen
```

`build=7 crash=1 no_mutant=94 ok=955 refused=36 seed_ruby_mismatch=10 wrong=76`. One case per seed and tier (67) was
reduced with `tools/reduce.rb` into `reduced/`; `reduced.tsv` reruns each on CRuby and Spinel. 66 still differ (the
`crash` one does not).

Not bugs, by Spinel's docs:

- `integer overflow in *` / `**`, `bignum too big to convert into 'long'`: the default `--int-overflow=raise`
  (docs/int-overflow.md) - `bigint_poly_container`, `bigint_small_and_large_results`, `bignum_downto_upto_to_a`,
  `poly_named_division_collision`, `rational_nil_components`.
- `cannot store X into an Array[Y]: a typed array holds one kind of element`, and its Hash form: a value whose kind is
  decided at run time stored into a typed container (docs/limitations.md, "A typed array holds one kind of element") -
  `array_fill_string_alias`, `array_fresh_frozen_push`, `each_with_object_seed_widens`, `hash_mixed_key_writes`,
  `hash_store_stored_value_read_back`.
- Operand evaluation order (open #11506): `string_to_s_receiver_rebind`, `typed_elem_store_slot_read_ran_first`.

Drafted into `../2026-12-02-recent-fixes/issues/` (19-26, and additions to 12 and 15): a compiler segfault, `frozen?` of a
Class value, `Object.const_defined?` of a module's constant, `Symbol#<=>` with a boxed argument, three C build failures,
builtin class methods on a class value (`Struct.new`, `Enumerator.new`, `Dir.glob`, `Process.pid`, `Data.define`,
`singleton_methods`, `singleton_class?`), and `Data.define` with a non-literal member.

Not drafted yet: `class_row_own_method` (`inherited`), `const_defined_runtime_name_lookup`, `data_no_struct_iterators`,
`enum_reopen_builtin_unowned_names_mixin`, `enumerable_multi_value_yield`, `exc_kwsplat_attrs_construct`,
`implied_site_undef_operators`, `instance_eval_class_body_self`, `issue_3082`, `issue_3213`,
`issue_3304_method_reflection`, `matchdata_object_method`, `method_call_shared_string_index_arity`,
`method_obj_comparable`, `nil_receiver_integer_argument_converted_after`, `process_spawn_exec_failure_reaped`,
`prune_unnamed_keyword_alias`, `struct_superclass_member_super`, `thread_handle_scoped_and_inspect`, `time_range_review`,
`undef_method_literal_in_class_body`, `computed_send_at_arm_class_index`, `const_defined_object_ancestors` (drafted as 21),
and the build cases `parentheses_struct_nil_target`, `string_upto_and_range` (their reductions do not shrink by hand).
