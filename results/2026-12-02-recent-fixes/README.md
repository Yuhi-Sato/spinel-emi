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

`widen/` and `safepoint/` hold each run's `summary.tsv`, `seeds.tsv` and `triage.txt` (one line per case; the case directories are not kept here). Not yet deduplicated against spinel-bughunt's findings or upstream issues.
First-look groups:

- methods missing on a boxed Class / Module value: `Array[]`, `BasicObject.new`, `Random.new`, `SizedQueue.new`,
  `const_defined?`, `class_eval`, `class_variable_defined?`, `ArgumentError.name` (maybe F077 / F230 family);
- Bignum on the boxed path: `2**80` raises `integer overflow in ** (RangeError)` (5 seeds);
- methods missing on boxed Array / Hash / Enumerator / Method: `slice_after`, `Hash#chunk`, `Enumerator#feed`,
  `Yielder#yield`, `Method#call`, `UnboundMethod#bind`, `Math.lgamma`;
- under GC stress (safepoint): `format` with `*` widths says `too few arguments` (3 seeds), a crash in
  `struct_aset_unbounded_box_fixed_member`;
- other output changes: `splat_gather_eval_order` (`[1, 2]` -> `[2, 1]`), `masgn_attr_long_value` (Struct name lost).
