# insert, with GC stress (2026-12-12)

Spinel master `1376a9a8d584568442611d7beee8c042750bcca4` (2026-12-12), built with `make deps && make`
(clang 18.1.3). CRuby 4.0.10. Mutator `mutators/insert.rb` from this repository, `--payload all --guard mix`.

```sh
ruby tools/recent_fixes.rb --repo SPINEL --since 2026-12-01 --spinel $SPINEL --out out/recent-dec
ruby mutators/insert.rb --tests @out/recent-dec/seeds.txt --limit 350 --mutants 3 --jobs 3 --seed 2 \
  --payload all --guard mix --gc-stress yes --spinel $SPINEL --out out/insert-recent-gc
ruby mutators/insert.rb --limit 350 --mutants 3 --jobs 3 --seed 7 \
  --payload all --guard mix --gc-stress yes --spinel $SPINEL --out out/insert-tests-gc
```

The second run uses Spinel's own `test/*.rb` (the compiler's checkout). `recent_fixes.rb --since 2026-12-01`
listed 1744 seeds; the run shuffled and took 350. Both runs pass `--gc-stress yes`.

| Run | ok | wrong | build | crash | other |
|---|---|---|---|---|---|
| recent-fix seeds | 895 | 33 | 12 | 2 | refused 64, mut_bad 5, seed_mismatch 4, seed_ruby_mismatch 9, seed_stress_crash 1 |
| Spinel `test/*.rb` | 936 | 12 | 7 | 1 | refused 66, mut_bad 1, seed_mismatch 3, seed_ruby_mismatch 6 |

67 failing mutants (45 wrong, 19 build, 3 crash) over about 50 seeds. `recent-gc/` and `tests-gc/` hold
`summary.tsv`, `seeds.tsv` and `triage.txt`. `mins/` holds the programs `tools/reduce.rb` wrote for the
cases that were reduced. Case directories are not kept here.

## Filed, then withdrawal requested

| Seed | Issue |
|---|---|
| `array_bsearch_without_block` | [matz/spinel#14835](https://github.com/matz/spinel/issues/14835) |
| `rational_non_numeric_operand` (crash) | [matz/spinel#14836](https://github.com/matz/spinel/issues/14836) |

Both: CRuby matches the seed, Spinel differs only with the inserted line, and the difference is not a row of
`docs/limitations.md`. No open or closed issue states the same failure.

These two were filed by `cursor[bot]`. The owner will refile them under his own account, so they were to be
closed as not planned with no comment (`gh issue close --reason "not planned"`). That call returned 403
`Resource not accessible by integration`: the bot is not a collaborator on matz/spinel, so it can open an issue
on the public repo and cannot close one. Both issues are still open. No comment was posted.

## Confirmed, not filed (cap of 2)

Reduced, and removing the inserted line makes Spinel match CRuby:

- `loop_stopiteration_result` (`mins/loop-stopiteration.rb`): a `break` inside `while ARGV.size > 99` in a `loop`
  makes `loop` answer `nil` instead of `1..3`. The same `loop` without that `while` answers `1..3`. Closed #3588
  was `loop` always answering `nil`; that shape is fixed.
- `hash_default_proc_assign_nil` (`mins/hash-default-proc.rb`): `h.default_proc = nil` answers `{}` (the receiver)
  when a later dead `h = nil` widens `h`. Missing keys are still `nil`. Closed #13921 was `NoMethodError` when the
  assigned value may be nil; that repro answers `"abab"` on this build.
- `dynamic_new_block_beside_yielding_initialize` (`mins/dynamic-new-segfault.rb`): a dead
  `kinds = Wrapped.new([1, 2].each)` segfaults `pick.(:wrapped).new`. Without that line Spinel prints
  `"custom 4 pr"`.
- `struct_subclass_keyword_init`: `anon = nil if false` (also `if ARGV.size > 99`) leaves `keyword_init?` true and
  drops `(keyword_init: true)` from `inspect` of `Class.new(K)`. Closed #3947 was the constant `Struct.new` form,
  which this seed still gets right.

Seen and not reduced: a dead `next` inside `define_method` is a C `continue` outside a loop (`const_get_literal_builtin_class_send_define`;
a `next` that does run fails the same way); a dead `attr_accessor` / `extend` leaves `gv___spinel_ver_N` undeclared
(`initialize_versions_construction_forms`, `hash_reopen_self_store`, `raise_block_initialize`); a dead `break` inside
`define_method` is a C `break` outside a loop (`define_method_body_named_capture_write`).

`reopen_yielding_method_unspliced_call` is `seed_stress_crash`: the seed itself dies under GC stress, before any
insertion. Not an insert finding.

## Dropped

Non-bugs, a row of `docs/limitations.md` (7 mutants, 5 seeds):

- `splice_boxed_scalar_widens_typed_array`, `late_ivar_widen_rebinds_nil_init`: a typed array holds one kind of element.
- `getter_pending_receiver_case`: "the hash was not widened for this store".
- `object_mixin_text_super`: `Exception#to_s` on a genuinely poly value falls back to `#<...:0x...>`.
- `class_eval_proc_local_def` (3 mutants): `NotImplementedError` for `instance_exec` of a proc whose `self` Spinel cannot rebind.

Duplicates of an already filed issue: 0. Nearby closed issues are named above where the shape differs.

## Ambiguous

- `int_step_bignum_step_block`, `map_next_nil_tail`, `lazy_chain_in_instance_eval_block`, `respond_to_missing_defined_in_method_body`:
  a `def` under `if ARGV.size > 99` (or `ARGV.each`) replaces the method that runs. `walk` answers `[[1]]`; a `map` tail
  that should be `nil` is a lambda. Closed #12963 fixed a `def` in the body of a top-level method. Unclear whether these
  are that bug in a block.
- `kernel_function_method_on_receiver`: `(v = [[1]]) if ARGV.size > 99` then `v.method(:format).call("%d", 7)` prints
  `"7"` instead of `"own"`. Close to #13691 and #13703 (Kernel method objects), which report errors rather than sprintf's result.
- `block_built_rows_op_assign_through_param`: expected `[[0, 0.5], [0, 0]]`, got empty. Not reduced. Close to #13734
  (a nested index op-assign drops a Float).
