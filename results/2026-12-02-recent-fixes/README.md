# widen / safepoint with recent-fix seeds (2026-12-02)

Spinel master `13ec4862e`, built with CRuby 4.0.10 (from the GitHub tag `v4.0.10`; prism 1.9.0 gem), Linux x86_64,
gcc 13.3.0. Mutators from this repository at `df9f1e6`.

Seeds: `seeds.txt` from `tools/recent_fixes.rb --since 2026-11-30` (309 fix commits, 349 tests; 209 pass the
harness filters). `fixes.tsv` maps each test to its commit and issues.

```sh
ruby tools/recent_fixes.rb --repo ~/src/spinel --since 2026-11-30 --out out/recent
ruby mutators/widen.rb --tests @out/recent/seeds.txt --limit 400 --mutants 4 --path mix --jobs 4 --seed 1 --out out/recent-widen
ruby mutators/safepoint.rb --tests @out/recent/seeds.txt --limit 400 --mutants 3 --jobs 4 --seed 1 --out out/recent-safepoint   # --gc-stress yes
```

| Run | ok | wrong | build | other |
|---|---|---|---|---|
| widen (`--path mix`) | 667 | 70 | 3 | compile_timeout 1, refused 25, no_mutant 45 |
| safepoint (GC stress) | 519 | 35 | 5 | stress_wrong 8, stress_crash 1, refused 40 |

`widen/` and `safepoint/` hold each run's `summary.tsv`, `seeds.tsv` and `triage.txt` (one line per case; the case directories are not kept here). Not yet deduplicated against upstream issues.
First-look groups:

- methods missing on a boxed Class / Module value: `Array[]`, `BasicObject.new`, `Random.new`, `SizedQueue.new`,
  `const_defined?`, `class_eval`, `class_variable_defined?`, `ArgumentError.name`;
- Bignum on the boxed path: `2**80` raises `integer overflow in ** (RangeError)` (5 seeds);
- methods missing on boxed Array / Hash / Enumerator / Method: `slice_after`, `Hash#chunk`, `Enumerator#feed`,
  `Yielder#yield`, `Method#call`, `UnboundMethod#bind`, `Math.lgamma`;
- under GC stress (safepoint): `format` with `*` widths says `too few arguments` (3 seeds), a crash in
  `struct_aset_unbounded_box_fixed_member`;
- other output changes: `splat_gather_eval_order` (`[1, 2]` -> `[2, 1]`), `masgn_attr_long_value` (Struct name lost).

## Reduced (`tools/reduce.rb`)

One case per seed, tool and tier (70 cases; the one `compile_timeout` is not reduced). `reduced/<tool>-<tier>-<case>.rb`
is each `min.rb`; `reduced.tsv` reruns each on CRuby and Spinel: the tier, and CRuby's and Spinel's first differing line
(or the first C error). All 70 still differ. Before grouping, two bugs of `reduce.rb` were fixed (parallel runs
overwrote each other's candidates; an output that differed only in an object address counted as a difference).

Groups (upstream issues searched by keyword, open and closed; "near" means a closed issue on a neighbouring path):

| Group | Cases (`reduced/`) | Upstream |
|---|---|---|
| `**` / Bignum on a widened receiver or exponent raises `integer overflow in **` or `bignum too big to convert into 'long'` | `bignum_bit_length_direct`, `bigint_recursive_division`, `integer_remainder_infinite`, `yield_to_s_next_value`, `big_rational_to_f_rounding`, `int_pow_negative_bignum` | none open; near #4679, #4665 |
| a reopened `Integer#bit_length` is skipped for a Bignum read from a Hash | `bignum_bit_length_reopen` | none |
| a builtin class or module method on a boxed Class / Module value: `Array[]` arity, `BasicObject.new`, `Random.new`, `SizedQueue.new`, `class_eval`, `name`, `const_defined?`, `const_get`, `class_variable_defined?`, `Math.lgamma` | `array_class_aref_splat`, `basicobject_new_object_methods`, `boxed_random_rand_root_reopen`, `sized_queue_push_closed_negative_timeout`, `class_method_itself`, `synth_itself_ignores_user_override`, `class_name_reader_handle`, `defined_process_rlimit_guard`, `errno_constants_nested`, `io_file_constants_reflection`, `remove_class_variable`, `math_lgamma_exact` | none open; near #12967 (program class methods), #12966 |
| a Kernel module function on a boxed `Kernel` is called private: `Kernel.raise`, `Kernel.public_send(:Array)`, `send(:Integer)` on a boxed Integer | `kernel_raise_initialize_versions`, `public_send_kernel_private`, `send_kernel_fn_builtin_receiver` | none |
| `Kernel.private_method_defined?` / `method_defined?` with a boxed name, or on a boxed Kernel | `kernel_def_reflect_vis_at_query` (widen and safepoint), `kernel_reopen_worded_def` | none |
| Method objects on a boxed receiver: `Method#call`, `super_method`, `bind`, `Integer#method` | `string_method_object_mutator` (widen and safepoint), `string_method_object_mutator_routes`, `bare_call_method_capture_self`, `method_bind_only_unbound`, `method_inspect_builtin`, `method_inspect_inherited_receiver` | near #12770 |
| an Enumerator / Yielder / Hash value that is boxed: `Yielder#yield`, `Enumerator#feed`, `Hash#chunk`, `Array#slice_after`, an Enumerator's inspect | `boxed_enumerator_item_steps`, `enumerator_derived_feed` (widen and safepoint), `chunk_key_equality` (widen and safepoint), `enumerator_window_streaming` | none open |
| `each(&method(:attr_accessor))` in a class body | `class_attr_loop_method_block` (widen and safepoint) | none |
| Struct with a member name or class that may be another value: `struct size differs`, the name lost from `inspect`, a `keyword_init` member lost from `to_h` | `struct_aset_boxed_member_widen`, `struct_aset_unbounded_box_fixed_member`, `masgn_attr_long_value`, `struct_super_unknown_keyword`, `struct_to_h_block_pair_value` (message wording) | near #12993 |
| `super(a, b)` in `method_missing` loses the arguments (`e.args` is `[]`) | `method_missing_super_operands`, `method_missing_super_proc_write` (widen and safepoint) | none |
| operand order: `x.push(h(log), *(log << 2; ...))` on a boxed receiver evaluates the splat first | `splat_gather_eval_order` | near #11506 |
| a Rational stored by `m[i][j] -= ...` into a nested Array (the seed's fix, #13369, on a neighbouring path) | `nested_index_op_assign_rational_rhs` | fix of #13369 |
| others, one case each | `bare_call_instance_eval_vcall`, `bare_call_public_send_private`, `dup_clone_initialize_dup_clone`, `elsif_ladder_nil_arm_meet`, `hash_struct_key_box_rooted`, `instance_eval_root_reopen_builtin_name`, `io_const_get_own_reopen`, `method_owner_on_class_value`, `nested_body_in_value_frame`, `queue_keyword_hash_shapes`, `string_slot_element_hold`, `uncaught_signal_exception_dies_quietly`, `undef_method_from_where_it_runs` | not searched one by one |
| C does not compile | `ctor_yield_initialize_splat_kwsplat` (`_t88` undeclared), `throw_as_value` and `lazy_chain_in_instance_eval_block` (`sp_int` from `sp_RbVal`), `lazy_stage_string_mutation_stages` (`sp_StrArray *` from `sp_RbVal`), `synth_itself_ignores_user_override` (`sp_box_sym`) | not searched one by one |

Safepoint mostly found the same groups as widen. Wrapping a receiver in `(Object.new; x)` alone is enough to break the
call: `Enumerator.new { |y| (Object.new; y).yield(1) }.to_a` raises NoMethodError on Spinel, while the same without the
wrapper answers `[1]` (why is not checked). Only the GC-stress tiers (`stress_wrong` in `format` with `*` widths, `stress_crash`) are its own; `reduce.rb`
has no tier for them yet.

## Rechecked (2026-12-02)

- The `**` / Bignum group is not a bug: Spinel's default `--int-overflow=raise` makes a Bignum only from a constant power
  (docs/int-overflow.md), and widening the base or the exponent makes the power non-constant. Under
  `--int-overflow=promote` five of those seven programs print what CRuby does; `big_rational_to_f_rounding` (promote is
  experimental) and `bignum_bit_length_reopen` still differ.
- The GC-stress cases are reduced too (`reduce.rb` now has `stress_wrong` and `stress_crash`): `reduced/safepoint-stress_*`.
  Three are one bug (`issues/01-...`); `struct_aset_unbounded_box_fixed_member` and
  `uncaught_signal_exception_dies_quietly` stop with "the mark reached a freed slot" and are not drafted yet.
- `issues/` has drafts for matz/spinel, each rechecked by hand and searched for upstream.
