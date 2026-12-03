# safepoint / widen on recent-fix, ruby/test and ruby/spec seeds (2026-12-03)

Spinel master `f70fa4ba9`, macOS arm64, Apple clang 21.0.0, CRuby 4.0.10. Findings were checked again on master
`1745f0da5` before they were filed. Mutators from this repository at `78f4216`.

Seeds:

- recent-fix: the 349 tests of `../2026-12-02-recent-fixes/seeds.txt`, read from the `f70fa4ba9` tree (`test/*.rb`).
- ruby/test: 889 programs built from CRuby's `test/ruby/*.rb`, one per test method (`rubytest-seeds/`).
- ruby/spec: 1,500 of the programs built from ruby/spec, one per example group (`rubyspec-seeds/`).

The seed sets of ruby/test and ruby/spec are not in this repository.

```sh
ruby mutators/safepoint.rb --tests @seeds.txt --limit 400 --mutants 3 --jobs 5 --seed 1 --out out/recent-safepoint   # and --seed 7
ruby mutators/widen.rb --tests @seeds.txt --limit 400 --mutants 4 --path mix --jobs 4 --seed 3 --out out/recent-widen
ruby mutators/safepoint.rb --tests 'rubytest-seeds/*.rb' --limit 900 --mutants 3 --jobs 8 --seed 1 --out out/rubytest-safepoint
ruby mutators/safepoint.rb --tests 'rubyspec-seeds/*.rb' --limit 1500 --mutants 3 --jobs 8 --seed 1 --out out/rubyspec-safepoint
```

| Run | ok | wrong | build | GC stress | other |
|---|---|---|---|---|---|
| recent-fix, widen (`--path mix`) | 671 | 62 | 3 | (not run) | compile_timeout 1, refused 34, no_mutant 50 |
| recent-fix, safepoint, seed 1 | 544 | 26 | 3 | stress_crash 1 | refused 40 |
| recent-fix, safepoint, seed 7 | 548 | 24 | 2 | stress_crash 1 | refused 40 |
| ruby/test, safepoint | 2,570 | 19 | 1 | stress_crash 2, stress_wrong 2, stress_timeout 1 | refused 70 |
| ruby/spec, safepoint | 4,444 | 8 | 0 | stress_crash 3, stress_wrong 2 | refused 43 |

Each directory holds the run's `summary.tsv`, `seeds.tsv` and `triage.txt`.

## Filed

19 issues, and two comments on matz/spinel#13390 (a GC root left out while an operand written `(f; x)` allocates:
`Rational(1, (f; bignum))`, `(f; x).coerce(y)`, `(f; []).pack((f; "x3x"))`).

| Issue | What | Run |
|---|---|---|
| [#13541](https://github.com/matz/spinel/issues/13541) | `Rational("1", 3)` reads the String as an address | found while reducing a recent-fix safepoint case |
| [#13542](https://github.com/matz/spinel/issues/13542) | `instance_exec((f; @s))` hands the block a copy of the String | recent-fix, safepoint |
| [#13543](https://github.com/matz/spinel/issues/13543) | `Integer#remainder(±Infinity)` answers a Float on a boxed Integer | recent-fix, widen |
| [#13544](https://github.com/matz/spinel/issues/13544) | argument order of `push` on a receiver that may be nil | recent-fix, widen |
| [#13545](https://github.com/matz/spinel/issues/13545) | `q.pop(**opts)` on a Queue that may be nil | recent-fix, widen |
| [#13546](https://github.com/matz/spinel/issues/13546) | `const_get` / `const_defined?` with `inherit` false in a local | recent-fix, widen |
| [#13547](https://github.com/matz/spinel/issues/13547) | `private_method_defined?` on a Kernel value out of an Array | recent-fix, widen |
| [#13548](https://github.com/matz/spinel/issues/13548) | `ceildiv(nil)` on a boxed Integer raises ZeroDivisionError | recent-fix, widen |
| [#13549](https://github.com/matz/spinel/issues/13549) | `Data.define(name)` with a member name a method answers | recent-fix, widen |
| [#13550](https://github.com/matz/spinel/issues/13550) | `lazy.each_slice(n)` / `lazy.first(n)` with a boxed `n`: the C does not build | recent-fix, widen |
| [#13551](https://github.com/matz/spinel/issues/13551) | `Kernel.raise E` through a Kernel value in a Hash | recent-fix, widen |
| [#13552](https://github.com/matz/spinel/issues/13552) | `each { }` on an `each_slice` Enumerator in a local answers an Array | recent-fix, safepoint |
| [#13554](https://github.com/matz/spinel/issues/13554) | `max` / `min` / `sort` of a Float Array with NaN do not raise | ruby/test, safepoint |
| [#13555](https://github.com/matz/spinel/issues/13555) | `throw (o), :ok` with the tag of an argumentless `catch` | ruby/test, safepoint |
| [#13556](https://github.com/matz/spinel/issues/13556) | `1.0.step(2.0, s)` with a String step raises TypeError | ruby/test, safepoint |
| [#13557](https://github.com/matz/spinel/issues/13557) | `(a)[1] += 0.5` leaves the Integer Array unchanged | recent-fix, widen and safepoint |
| [#13558](https://github.com/matz/spinel/issues/13558) | `combination` etc. with a block, used as a value | ruby/test, safepoint |
| [#13559](https://github.com/matz/spinel/issues/13559) | `((f; pr) << pr2).call("Ruby")` carries the String as an Integer | ruby/spec, safepoint |
| [#13560](https://github.com/matz/spinel/issues/13560) | `Struct#[]` with a String member name in a local | ruby/spec, safepoint |

Not filed:

- `Integer#bit_length` reopened, on a boxed Bignum: open as matz/spinel#13454.
- `(f; y).yield` on an `Enumerator::Yielder`: matz/spinel#13451, fixed after `f70fa4ba9`.
- The widen cases that raise NoMethodError for a builtin method on a boxed receiver (most of the 62 `wrong`): upstream's
  `builtin_row` probe enumerates this family.
- `ctor_yield_initialize_splat_kwsplat` (an undeclared C temporary): the reduced program still fails, but no smaller
  form was found by hand.
- A `class` body inside a block, which Spinel refuses.
