# ActiveSupport tests as seeds, without mutation and with five mutators (2026-12-05)

Seeds made by `tools/rails_seeds.rb` from the ActiveSupport tests of a Rails checkout at `bf6f1d5ca4` (2026-10-19), with
Spinel master `e49c2fa53`; the mutators ran with the same build. macOS arm64, Apple clang 21.0.0, CRuby 4.0.10. The
mutators are those of this repository at `9d57a55`. Every finding was checked again on the newest master before filing
(`7490b2fee`, then `2d0038ce8`). The seeds are not in this repository: the tool makes them again from a checkout.

```sh
ruby tools/rails_seeds.rb --rails RAILS --spinel SPINEL --out out/rails-seeds
T='out/rails-seeds/seeds/*.rb'
ruby mutators/widen.rb     --tests "$T" --limit 238 --jobs 5 --mutants 3 --path mix --seed 1 --out out/rails-widen
ruby mutators/safepoint.rb --tests "$T" --limit 238 --jobs 5 --mutants 3 --seed 1 --out out/rails-safepoint
ruby mutators/pollute.rb   --tests "$T" --limit 238 --jobs 5 --mutants 3 --edits 2 --names mix --seed 1 --out out/rails-pollute
ruby mutators/insert.rb    --tests "$T" --limit 238 --jobs 5 --mutants 3 --seed 1 --out out/rails-insert
ruby mutators/live.rb      --tests "$T" --limit 238 --jobs 5 --mutants 3 --mode mix --seed 1 --out out/rails-live
```

## Seeds

3,265 test methods in 183 files. `seeds-stats.tsv` gives each one's outcome and the program's size in lines.

| Outcome | Methods | |
|---|---|---|
| seed | 238 | CRuby passes every assertion and Spinel prints the same; 77 are HashWithIndifferentAccess tests |
| spinel_mismatch, build_fail | 39, 23 | Spinel gets the program wrong without mutation (below) |
| refused | 187 | Spinel refuses it, most often for `define_method` with a block parameter, `Module#name`, `singleton_class`, `...` and `include` called on a class held in a variable |
| too_big | 218 | over 3,000 lines once the code it reaches is inlined (mostly the time and date files) |
| ruby_fail | 483 | CRuby fails on the assembled program: BigDecimal, YAML, Logger, Builder and other libraries the tool does not stub |
| skip_src, skip_harness | 1,997, 56 | the test uses what the harness cannot compare (`Testing::`, time zones, `ENV`, `Logger`, `Ractor`, threads, IO, ...) |
| ruby_ng, ruby_no_assert | 5, 19 | an assertion fails in CRuby too, or the test asserts nothing |

## Runs

| Run | ok | wrong | build | other |
|---|---|---|---|---|
| widen (`--path mix`) | 707 | 2 | 0 | refused 1, no_mutant 4 |
| safepoint (GC stress) | 705 | 0 | 4 | refused 5 |
| pollute | 712 | 1 | 0 | refused 1 |
| insert | 710 | 0 | 0 | refused 4 |
| live (`--mode mix`) | 498 | 3 | 2 | compile_timeout 1, refused 43, mut_bad 158, no_mutant 9 |

Each directory holds the run's `summary.tsv`, `seeds.tsv` and `triage.txt`. live's 158 `mut_bad` are mutants CRuby
itself answers differently (a wrap that changes what a class body or a `def` means), not Spinel's.

## Filed

From the 62 programs Spinel got wrong without mutation:

| Issue | What | Tests |
|---|---|---|
| [#13912](https://github.com/matz/spinel/issues/13912) | `h.transform_keys!` through a parameter given Hashes of two kinds raises TypeError | `HashExtTest` |
| [#13913](https://github.com/matz/spinel/issues/13913) | a store of another kind through `self` in a method added to Hash raises TypeError | `HashExtTest` |
| [#13914](https://github.com/matz/spinel/issues/13914) | `replace(o.merge(self))` in a method added to Hash drops `o`'s default proc | `HashExtTest` |
| [#13915](https://github.com/matz/spinel/issues/13915) | an unfrozen String subclass instance as a Hash key comes back a String | `HashExtToParamTests` |
| [#13918](https://github.com/matz/spinel/issues/13918) | `o.instance_eval(&pr)` with objects of two classes raises NoMethodError | `LazyLoadHooksTest` (10) |
| [#13919](https://github.com/matz/spinel/issues/13919) | a method added to `Module` is not reached from a class or a module | `RemoveMethodTest`, `AnonymousTest` |
| [#13920](https://github.com/matz/spinel/issues/13920) | `Thread.handle_interrupt` / `pending_interrupt?` raise NoMethodError | `ThreadMonitorTest` (3) |
| [#13921](https://github.com/matz/spinel/issues/13921) | `h.default_proc = x` with `x` that may be nil raises NoMethodError | `HashWithIndifferentAccessTest` (9) |
| [#13922](https://github.com/matz/spinel/issues/13922) | a class's own `transform_keys!` / `transform_values!` with a block are not called | `HashWithIndifferentAccessTest` |
| [#13923](https://github.com/matz/spinel/issues/13923) | `Hash#dig` / `Array#dig` do not call a subclass's `dig` | `HashWithIndifferentAccessTest` |
| [#13924](https://github.com/matz/spinel/issues/13924) | `fetch_values(k, &b)` with a block parameter ignores the block | `HashWithIndifferentAccessTest` |
| [#13925](https://github.com/matz/spinel/issues/13925) | `send(*args, &b)` in a program that spells `throw`, `catch`, `exit` or `abort`: the C does not build | `ObjectTryTest` (all 23) |
| [#13926](https://github.com/matz/spinel/issues/13926) | `public_send(*args, &block)` in `Object#try` raises NoMethodError for `to_s` | `ObjectTryTest` |
| [#13927](https://github.com/matz/spinel/issues/13927) | `instance_eval(&b)` in a method of String or Array raises NoMethodError | `ObjectTryTest` (2) |
| [#13928](https://github.com/matz/spinel/issues/13928) | `o.send(m)` of a name another class answers skips `method_missing` | `ObjectTryTest` |
| [#13929](https://github.com/matz/spinel/issues/13929) | `n.times(&b)` with no block given raises LocalJumpError, not an Enumerator | found while reducing `ObjectTryTest` |

From the mutants:

| Issue | What | Run |
|---|---|---|
| [#13916](https://github.com/matz/spinel/issues/13916) | `k.new("x")` on a String subclass held in a parameter raises NoMethodError | widen |
| [#13917](https://github.com/matz/spinel/issues/13917) | the value of `String.class_eval { }` raises NoMethodError where it is used | widen |
| [#13931](https://github.com/matz/spinel/issues/13931) | a `def` under a run-time condition in a reopened builtin is called by its internal name `m#__cond1` | live (also the compile_timeout) |
| [#13932](https://github.com/matz/spinel/issues/13932) | `-> { public }.call` in a class body does not change the default visibility | live |
| [#13933](https://github.com/matz/spinel/issues/13933) | `@h.is_a?(Float) ? @h * 1.0 : @h` with a Hash ivar: the C does not build | live (both builds) |
| [#13934](https://github.com/matz/spinel/issues/13934) | `h.replace(o)` with `o` that has `to_hash` raises NoMethodError | a live reduction that drifted |

Comment added: [#13886](https://github.com/matz/spinel/issues/13886#issuecomment-7437092773) (`map!` / `collect!`
broken by a class of the program that defines `map!`; pollute).

Before this run, the drafts of an earlier ActiveSupport core_ext experiment were filed as #13887–#13896.

Not filed:

- `self.class` in a method added to Hash answering Hash for a subclass instance (`deep_stringify_keys`, `extract!` on a
  HashWithIndifferentAccess): matz/spinel#13887.
- `numeric_ext` Integer overflow: `--int-overflow=raise` is the documented default. `grouping_test`: the typed-array
  limit of docs/limitations.md. `extract_options_test` and `inclusion_test`: #13887 and #13888.
- `self.default_proc = ...` in `HashWithIndifferentAccess#initialize`: Spinel warns that it is not supported; the form
  that is not warned is #13921.
- The four safepoint build failures: the compiler died of SIGSEGV on them at `e49c2fa53` and `7490b2fee`; `2d0038ce8`
  compiles them, and the programs answer right, also under `SPINEL_GC_STRESS=2 SPINEL_GC_VERIFY=1`.

Open:

- live's `test_replace_with_to_hash_conversion` mutant (`begin def []=(key, value) ... end end` in
  HashWithIndifferentAccess, and an inserted `@nested_symbols = (@nested_symbols.nil? ? nil : @nested_symbols)` in its
  `update`) raises "undefined method '[]=' for an instance of Hash" on `2d0038ce8` too. Its first reduction drifted to
  #13934; a reduction pinned to that message was stopped unfinished.
