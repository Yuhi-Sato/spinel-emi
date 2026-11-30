# spinel-emi

EMI (Equivalence Modulo Inputs) testing for [Spinel](https://github.com/matz/spinel), the Ruby AOT compiler that
infers types over the whole program and emits C.

EMI changes a program in a way that does not change what it does on a given input, then checks that the compiler's
output program still behaves the same. No oracle is needed beyond the original program's own output.

It works well on Spinel because Spinel's type inference sees code that never runs. A line such as
`x = nil if ARGV.size > 99` never runs, but it widens the type of `x`, so the same program is compiled along a
different path (boxed or poly values instead of typed ones). Any change in Spinel's output is a bug.

## Requirements

- CRuby 3.3 or later (uses the bundled `prism` and `coverage`). CRuby is used to check that each mutant still means
  the same thing.
- A Spinel build. Seeds are Spinel's own tests (`test/*.rb` with a `.expected` file).

## Tools

| Tool | Strategy |
|---|---|
| `emi/emi.rb` | Insert code that never runs, under a guard Spinel cannot decide at compile time (`if ARGV.size > 99`, `unless`, `while`, `case`, `&&`, `ARGV.each { }`, an empty `rescue`, ...). Payloads: assignments of another type, `<<`, calls with other argument types, `x = nil`, `def` of an existing name, `include` / `prepend`, `raise` / `return` / `break`, wrong arity, ... |
| `emi/delete.rb` | Delete code that CRuby's line coverage says never ran (statements, uncalled `def`s, `else` / `when` / `in` / `rescue` arms). Orion, Le et al., PLDI 2014. |
| `emi/live.rb` | Semantics-preserving edits to code that runs: identities on locals (`x = [x][0]`, ...) and wrappers that still run a statement once (`if ARGV.size < 100`, `begin ... ensure`, `1.times`, a lambda, ...). Hermes, Sun et al., OOPSLA 2016. |
| `emi/reorder.rb` | Swap two adjacent definitions of one body (`def`, `class`, `module`, `attr_*`, `alias`, `include` / `prepend` / `extend`, visibility words, constant writes of literals). Exercises when Spinel decides a definition takes effect (its load model). |
| `emi/rename.rb` | Rename one local, method or class everywhere to a fresh name that collides with C: keywords (`int`, `struct`), libc and macro names (`main`, `errno`, `printf`, `NULL`, `FILE`), the runtime's prefixes (`sp_int`, `lv_x`), very long and non-ASCII names. |
| `emi/recent_fixes.rb` | List Spinel's recent fix commits (they change the compiler or runtime and add `test/*.rb`) and their tests, from a git checkout: `seeds.txt` for seeding a run with the shapes that were just fixed, and `fixes.tsv` mapping each test to its commit and issues. |
| `emi/fix_report.rb` | Per fix commit of `recent_fixes.rb`: whether a mutant of its tests differs on Spinel (the fix did not reach a neighbouring path), with the share of tested fixes that did. Needs the `seeds.tsv` of the run. |
| `emi/harness.rb` | Shared driver: picks seeds, builds each one with Spinel and checks it against `.expected`, checks that CRuby prints the same for each mutant, then builds and runs the mutant with Spinel. |
| `emi/triage.rb` | One line per case of an output directory: the edits and the first difference or C error. |

Each mutant is kept only if CRuby's output is unchanged. A kept mutant whose Spinel build differs is sorted into a
tier: `wrong` (output differs), `build` (the C does not compile), `crash`, `timeout` or `refused` (Spinel refuses the
program; counted only).

## Usage

The compiler is `--spinel PATH`, else `$SPINEL`, else `spinel` on `PATH`. The seeds are `--tests GLOB`, else
`$SPINEL_TESTS`, else `test/*.rb` of the Spinel checkout (built with `make`) that the compiler lives in.

```sh
export SPINEL=~/src/spinel/spinel     # seeds: ~/src/spinel/test/*.rb
```

```sh
ruby emi/emi.rb --limit 400 --mutants 3 --jobs 4 --seed 2 --out out/insert
ruby emi/emi.rb --payload new|classic|all --guard if|unless|modifier|while|case|and|each|rescue|false|mix ...
ruby emi/delete.rb --limit 12100 --mutants 4 --jobs 4 --seed 2 --out out/delete
ruby emi/live.rb --limit 300 --mutants 4 --mode ident|wrap|mix --out out/live
ruby emi/reorder.rb --limit 400 --mutants 3 --edits 2 --out out/reorder
ruby emi/rename.rb --limit 400 --mutants 3 --kind local|method|class|mix --out out/rename
ruby emi/recent_fixes.rb --repo ~/src/spinel-git --since 2026-11-01 --out out/recent
ruby emi/fix_report.rb out/recent/fixes.tsv out/widen-recent
ruby emi/triage.rb out/delete
```

`reorder.rb` and `rename.rb` are metamorphic relations rather than EMI in the strict sense (the edit is not tied to the
input), but they use the same driver and the same check: CRuby's output must not change, and then Spinel's must not
either.

`--seed` picks the seeds and the edits, so a run can be repeated.

## Results

From late November 2026, these tools found 50 bugs that were filed on matz/spinel, for example
[#12768](https://github.com/matz/spinel/issues/12768), [#12798](https://github.com/matz/spinel/issues/12798),
[#12960](https://github.com/matz/spinel/issues/12960) (a compiler segfault) and
[#12975](https://github.com/matz/spinel/issues/12975).

Before filing a candidate:

- reduce it,
- check that removing the inserted line (or putting back the deleted one) makes Spinel right again,
- check that the difference is not one of Spinel's documented limitations (`docs/limitations.md`).

## License

MIT. See [LICENSE](LICENSE).
