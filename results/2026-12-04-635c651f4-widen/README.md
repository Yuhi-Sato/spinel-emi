# widen on the rest of the ruby/spec seeds and again on ruby/test seeds, safepoint again on ruby/spec seeds (2026-12-04, Spinel 635c651f4)

Spinel master `635c651f4`, macOS arm64, Apple clang 21.0.0, CRuby 4.0.10. Mutators from this repository at `978c4dd`.
The ruby/spec run took the 2,720 ruby/spec programs that `../2026-12-04-rubyspec-rubytest-widen-safepoint/` had not
widened; the ruby/test run used the same ruby/test programs with another seed.

```sh
ruby mutators/widen.rb --tests @rubyspec-widen-unused.txt --limit 2720 --mutants 3 --path mix --jobs 5 --seed 13 --out out/635-rubyspec2-widen
ruby mutators/widen.rb --tests 'rubytest-seeds/*.rb' --limit 900 --mutants 4 --path mix --jobs 2 --seed 17 --out out/635-rubytest-widen2
```

Afterwards, safepoint ran again on 2,500 of the ruby/spec programs, with GC stress:

```sh
ruby mutators/safepoint.rb --tests 'rubyspec-seeds/*.rb' --limit 2500 --mutants 3 --jobs 5 --seed 23 --out out/635-rubyspec-safepoint3
```

| Run | ok | wrong | build | GC stress | other |
|---|---|---|---|---|---|
| ruby/spec (not yet widened), widen (`--path mix`) | 7,955 | 159 | 2 | (not run) | refused 37, no_mutant 5, mut_bad 2 |
| ruby/test, widen (`--path mix`, seed 17) | 3,539 | 12 | 0 | (not run) | refused 4, no_mutant 1 |
| ruby/spec, safepoint (seed 23) | 7,453 | 15 | 3 | stress_crash 9, stress_wrong 2 | refused 14, mut_bad 4 |

Each directory holds the run's `summary.tsv`, `seeds.tsv` and `triage.txt`.

## Filed

| Issue | What | Run |
|---|---|---|
| [#13619](https://github.com/matz/spinel/issues/13619) | `(-1..1).step(s)` with a boxed Float step raises "step can't be 0" | ruby/spec |
| [#13620](https://github.com/matz/spinel/issues/13620) | `333[r]` with a boxed Range raises TypeError | ruby/spec |
| [#13621](https://github.com/matz/spinel/issues/13621) | `q.first` on a boxed beginless Range answers the smallest C long | ruby/spec |
| [#13622](https://github.com/matz/spinel/issues/13622) | `first(3)` / `each` on an endless String Range that may be nil raise RangeError | ruby/spec |
| [#13623](https://github.com/matz/spinel/issues/13623) | `downto` / `upto` with a boxed Float or Rational bound go one step too far | ruby/spec |
| [#13624](https://github.com/matz/spinel/issues/13624) | `g[{a: 1}]` on a boxed `->(**x)` lambda does not raise ArgumentError | ruby/test |
| [#13625](https://github.com/matz/spinel/issues/13625) | `id(a).fill { }` whose block raises loses the elements already filled | ruby/spec |
| [#13626](https://github.com/matz/spinel/issues/13626) | `fill` with a boxed Range raises TypeError | ruby/spec |
| [#13627](https://github.com/matz/spinel/issues/13627) | `frozen?` on a boxed frozen Proc answers false | ruby/spec |
| [#13628](https://github.com/matz/spinel/issues/13628) | `bytesplice` with a boxed Range raises NoMethodError | ruby/spec |
| [#13629](https://github.com/matz/spinel/issues/13629) | `chomp` / `chomp!` with a boxed nil raise TypeError | ruby/spec |
| [#13630](https://github.com/matz/spinel/issues/13630) | `t[re, 1] = "d"` with a boxed Regexp raises TypeError | ruby/spec |
| [#13631](https://github.com/matz/spinel/issues/13631) | `match` on a boxed Symbol raises TypeError | ruby/spec |
| [#13632](https://github.com/matz/spinel/issues/13632) | `defined?(id(@u))` with an unset ivar answers "method" | ruby/spec |
| [#13633](https://github.com/matz/spinel/issues/13633) | `[1].map(&o)` with a boxed object defining `to_proc` raises NoMethodError | ruby/spec |
| [#13635](https://github.com/matz/spinel/issues/13635) | Under GC stress: Integer `+` / `-` / `*` / `div` with a Bignum written `(f; x)`, `Rational(1, (f; x))`, `coerce` on `(f; x)` | ruby/spec, safepoint |

Comments added:

- [#13582](https://github.com/matz/spinel/issues/13582#issuecomment-7386824738): `MatchData#[]` with a boxed Range.
- [#13600](https://github.com/matz/spinel/issues/13600#issuecomment-7386825894): a group name given as a boxed String.
- [#13584](https://github.com/matz/spinel/issues/13584#issuecomment-7386826936): `KeyError` with keywords, built through a
  class value (ruby/test).

Not filed:

- Already filed: the `sub` / `gsub` Hash-replacement build failures (#13605), `Time#deconstruct_keys` (#13592),
  `Symbol#casecmp` (#13610), `Rational` with a boxed Bignum (#13603), `MatchData` with a boxed receiver (#13599),
  `Time.at` with a boxed Integer or Rational (#13583), and `SignalException` (the #13584 comment).
- The known families: NoMethodError for a builtin method on a boxed receiver or class value, integer overflow in `**`,
  and Spinel's own refusals ("can't store ... through a boxed receiver", "a typed array holds one kind of element",
  "can't store a default proc in a Hash through a boxed receiver").
- NotImplementedError for a Float Range end in `step`, a run-time Float Range begin in `bsearch`, and `:turkic`
  case mapping: documented limits.
- safepoint: `1.downto((f; "A"))` not building (#13594), `md.bytebegin(1)` for an unmatched group (#13577),
  `defined?((f; r).m::B)` (#13595), Struct / Time `deconstruct_keys` (#13591, #13592), `transform_keys!` (the #13576
  comment), Struct and String subclasses built through a class value (the known NoMethodError family), and the
  `pack` GC-stress case (the #13390 comment; right when reduced).
- `sort!` with a block answering through an ivar (ruby/test `test_sort_0`): did not reproduce once reduced.
