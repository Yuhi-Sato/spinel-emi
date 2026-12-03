# widen on ruby/test and ruby/spec seeds, safepoint on more ruby/spec seeds (2026-12-04)

Spinel master `65d9fd86b`, macOS arm64, Apple clang 21.0.0, CRuby 4.0.10. Mutators from this repository at `1dedf2b`.
Seeds are the ruby/test and ruby/spec programs of `../2026-12-03-safepoint-widen/` (not in this repository); the
safepoint run took 2,000 of the ruby/spec programs that the 2026-12-03 run had not used.

```sh
ruby mutators/widen.rb --tests 'rubytest-seeds/*.rb' --limit 900 --mutants 3 --path mix --jobs 3 --seed 5 --out out/rubytest-widen
ruby mutators/safepoint.rb --tests @rubyspec-unused.txt --limit 2000 --mutants 3 --jobs 5 --seed 2 --out out/rubyspec2-safepoint
ruby mutators/widen.rb --tests 'rubyspec-seeds/*.rb' --limit 2500 --mutants 3 --path mix --jobs 3 --seed 11 --out out/rubyspec-widen
```

| Run | ok | wrong | build | GC stress | other |
|---|---|---|---|---|---|
| ruby/test, widen (`--path mix`) | 2,653 | 10 | 0 | (not run) | refused 2, no_mutant 2 |
| ruby/spec (unused), safepoint | 5,963 | 18 | 6 | stress_crash 4, stress_wrong 1 | refused 7, mut_bad 1 |
| ruby/spec, widen (`--path mix`) | 7,323 | 139 | 6 | (not run) | refused 24, no_mutant 7, mut_bad 1 |

Each directory holds the run's `summary.tsv`, `seeds.tsv` and `triage.txt`.

## Filed

| Issue | What | Run |
|---|---|---|
| [#13576](https://github.com/matz/spinel/issues/13576) | `(f; h).replace({1 => 2})` on a Hash made as `{}`; `update` through a value that may be nil | 2026-12-03 ruby/spec safepoint (+ comment: `transform_keys!`) |
| [#13577](https://github.com/matz/spinel/issues/13577) | `x = md.begin(1)` / `md.end(1)` for an unmatched group raises TypeError | 2026-12-03 ruby/spec and ruby/test safepoint |
| [#13578](https://github.com/matz/spinel/issues/13578) | `defined?((f; a)[0] = 1)` answers "expression" | 2026-12-03 ruby/spec safepoint |
| [#13581](https://github.com/matz/spinel/issues/13581) | `truncate(-n)` etc. on a Bignum that may be nil answer it unchanged | ruby/test, widen |
| [#13582](https://github.com/matz/spinel/issues/13582) | `MatchData#values_at` with a Range that may be nil | ruby/test, widen |
| [#13583](https://github.com/matz/spinel/issues/13583) | `Time.at` with a boxed Integer or Rational goes through a Float (+ comment: sub-second argument) | ruby/test and ruby/spec, widen |
| [#13584](https://github.com/matz/spinel/issues/13584) | `NameError` / `NoMethodError` built through a class value | ruby/test, widen |
| [#13585](https://github.com/matz/spinel/issues/13585) | frozen Integer Array from an ivar: `unshift("a")` raises TypeError | ruby/test, widen |
| [#13591](https://github.com/matz/spinel/issues/13591) | `Struct#deconstruct_keys` with a key Array in a local | ruby/spec, safepoint |
| [#13592](https://github.com/matz/spinel/issues/13592) | `Time#deconstruct_keys` with a key Array in a local answers every key | ruby/spec, safepoint |
| [#13593](https://github.com/matz/spinel/issues/13593) | `Struct#values_at(0..1, k)` raises TypeError | ruby/spec, safepoint |
| [#13594](https://github.com/matz/spinel/issues/13594) | `1.upto(s)` with a String local: the C does not build | ruby/spec, safepoint |
| [#13595](https://github.com/matz/spinel/issues/13595) | `defined?(M.m::B)` answers nil | ruby/spec, safepoint |
| [#13598](https://github.com/matz/spinel/issues/13598) | `x <=> Complex(2)` on a boxed real Complex answers nil | ruby/spec, widen |
| [#13599](https://github.com/matz/spinel/issues/13599) | `m[3..]` / `m[1, 2]` on a MatchData that may be nil | ruby/spec, widen |
| [#13600](https://github.com/matz/spinel/issues/13600) | MatchData methods with a group-name Symbol in a mixed value | ruby/spec, widen |
| [#13601](https://github.com/matz/spinel/issues/13601) | `e.exception(e)` through a boxed argument answers a copy | ruby/spec, widen |
| [#13602](https://github.com/matz/spinel/issues/13602) | `reverse_each.size` on a String Range that may be nil answers 26 | ruby/spec, widen |
| [#13603](https://github.com/matz/spinel/issues/13603) | `Rational(c, 4)` with a Bignum that may be nil raises RangeError | ruby/spec, widen |
| [#13604](https://github.com/matz/spinel/issues/13604) | `defined?(k.puts)` with Kernel in a mixed value answers "expression" | ruby/spec, widen |
| [#13605](https://github.com/matz/spinel/issues/13605) | `sub` / `gsub` with a Hash replacement and a boxed pattern: the C does not build | ruby/spec, widen |
| [#13606](https://github.com/matz/spinel/issues/13606) | `Time.at(0, 123, u)` with a boxed unit: the C does not build | ruby/spec, widen |
| [#13609](https://github.com/matz/spinel/issues/13609) | `(1.0..2.0).step(0.5) { \|x\| p id(x) }` with a polymorphic `id` raises TypeError | ruby/spec, widen |
| [#13610](https://github.com/matz/spinel/issues/13610) | `:a.casecmp?(s)` with a Symbol in a mixed value answers nil | ruby/spec, widen |
| [#13611](https://github.com/matz/spinel/issues/13611) | `Complex.polar(c)` with a boxed real Complex raises RangeError | ruby/spec, widen |
| [#13612](https://github.com/matz/spinel/issues/13612) | `Hash[h]` keeps the default proc of a Hash made by `k.new { }` through a class value | ruby/spec, widen |
| [#13613](https://github.com/matz/spinel/issues/13613) | `product(...) { }` on a boxed Array answers another object | ruby/spec, widen |

Comment added later: [#13584](https://github.com/matz/spinel/issues/13584#issuecomment-7384716313) (`SignalException`
built through a class value).

Not filed:

- Integer overflow on a boxed Integer (`id(2) ** 64` raises RangeError): `--int-overflow=raise` is the documented default.
- `(f; s).replace("b")` on a String literal: String literals are frozen in Spinel, as documented.
- NoMethodError for a builtin method on a boxed receiver or class value (`Class.new`, `Time.utc`, `Struct.new`,
  `Encoding.default_internal`, `MatchData#named_captures`, ...): upstream's `builtin_row` probe and matz/spinel#13476
  cover this family.
- `Array#fill` / `[]=` through a boxed receiver raising "can't store String in an Array of Integer through a boxed
  receiver": Spinel's own run-time refusal, whose message names the limit (not checked against the docs).
- The `pack` and `Rational(3, (f; -big))` GC-stress cases: the forms already commented on matz/spinel#13390.
- NotImplementedError for a Float Range end in `step` / `bsearch`, `String#upto`, and `capitalize(:ascii)` on non-ASCII
  text: documented limits.
