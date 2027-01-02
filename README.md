# spinel-emi

EMI (Equivalence Modulo Inputs) testing for [Spinel](https://github.com/matz/spinel), the Ruby AOT compiler that
infers types over the whole program and emits C.

EMI changes a program in a way that does not change what it does on a given input, then checks that the compiler's
output program still behaves the same. No oracle is needed beyond the original program's own output.

It works well on Spinel because Spinel's type inference sees code that never runs. A line such as
`x = nil if ARGV.size > 99` never runs, but it widens the type of `x`, so the same program is compiled along a
different path (boxed or poly values instead of typed ones). Any change in Spinel's output is a bug.

## Requirements

Use CRuby 3.3 or later. The mutators need Prism 1.0 or later.
From this checkout, use Bundler to install the gems and run the tests.

```sh
bundle install
bundle exec bin/spinel-emi help
bundle exec rake test
```

The tests use [a stand-in compiler](test/support/fake_spinel). To check Spinel itself, build it with `make deps`
and `make` in its checkout. Set `SPINEL` to the resulting executable, then run these commands in `spinel-emi`.

```sh
export SPINEL=~/src/spinel/bin/spinel
bundle exec bin/spinel-emi insert --limit 4 --mutants 1 --jobs 2 --seed 1 --out out/insert
bundle exec bin/spinel-emi triage out/insert
```

`insert` samples up to four of Spinel's tests and prints counts. Check `out/insert/seeds.tsv` for each seed's
result. `triage` prints one entry per saved case and prints nothing if there are none.

See [Usage](#usage) for options, [Mutators](#mutators) for strategies, and [Tools](#tools) for reporting and reduction.

## What EMI is

EMI was introduced by Le, Afshari and Su for testing C compilers (PLDI 2014, see [Papers](#papers)).

Take a program `P` and an input `I`. Programs `P` and `P'` are *equivalent modulo `I`* when they produce the same
output on `I`, even though they may differ on other inputs. Running `P` on `I` with a profiler shows which code runs.
Code that does not run on `I` can be deleted, inserted or changed freely, and the result is still equivalent to `P`
modulo `I`. Each such `P'` is a new test case:

1. Run `P` on `I` and record its output and which code runs.
2. Make variants `P'` by editing only code that does not run on `I` (or by edits known to keep the result on `I`).
3. Compile each `P'` with the compiler under test and run it on `I`.
4. If the output differs from that of `P`, the compiler has miscompiled `P` or `P'`.

The compiler cannot know which code runs on `I`, so it must treat each `P'` as a different program. Its analyses
and optimizations (here: Spinel's type inference) take different decisions, while the expected output stays fixed.
Compared with other approaches:

- Differential testing (as in Csmith) needs two or more compilers that agree. EMI needs only one compiler.
- Random program generators need programs free of undefined behavior. EMI starts from any existing program, so every
  test of the compiler becomes a seed that yields many variants.

The papers made EMI in three steps, and each mutator below follows one of them:

| Paper | Edit | Here |
|---|---|---|
| Orion (PLDI 2014) | Randomly delete statements that do not run on `I`. | `mutators/delete.rb` |
| Athena (OOPSLA 2015) | Insert and delete code in regions that do not run, guided by MCMC search toward variants that differ more. | `mutators/insert.rb` (insertion, random rather than MCMC) |
| Hermes (OOPSLA 2016) | Insert code into regions that *do* run, made so that it does not change the result. | `mutators/live.rb` |

### Applied to Spinel

Spinel's tests take no input, so `I` is "no arguments". A guard such as `ARGV.size > 99` is false on `I`, but Spinel
cannot decide it at compile time, so it compiles the code under it. Since Spinel infers types over the whole program,
code that never runs still changes the types of locals, ivars and method returns, which makes this a sharper test
than for C compilers, where dead code mostly affects optimization.

The papers trust the profiler to say that an edit keeps the result. Here CRuby checks it instead: every mutant is run
with CRuby, and it is kept only if CRuby prints the same as for the original program. This also covers edits that
coverage alone cannot justify (for example `raise` under a guard or a renamed method).

### Papers

- Vu Le, Mehrdad Afshari, Zhendong Su. *Compiler Validation via Equivalence Modulo Inputs.* PLDI 2014.
  [doi:10.1145/2594291.2594334](https://doi.org/10.1145/2594291.2594334) (the original EMI paper, Orion)
- Vu Le, Chengnian Sun, Zhendong Su. *Finding Deep Compiler Bugs via Guided Stochastic Program Mutation.*
  OOPSLA 2015. [doi:10.1145/2814270.2814319](https://doi.org/10.1145/2814270.2814319) (Athena)
- Chengnian Sun, Vu Le, Zhendong Su. *Finding Compiler Bugs via Live Code Mutation.* OOPSLA 2016.
  [doi:10.1145/2983990.2984038](https://doi.org/10.1145/2983990.2984038) (Hermes)

## Mutators

`mutators/` has one file per strategy, each run on its own:

| Mutator | Strategy |
|---|---|
| `mutators/insert.rb` | Insert code that never runs, under a guard Spinel cannot decide at compile time (`if ARGV.size > 99`, `unless`, `while`, `case`, `&&`, `ARGV.each { }`, an empty `rescue`, ...). Payloads: assignments of another type, `<<`, calls with other argument types, `x = nil`, `def` of an existing name, `include` / `prepend` / `extend` (of a builtin module only where Spinel does not refuse it), `raise` / `return` / `break`, wrong arity, ... |
| `mutators/delete.rb` | Delete code that CRuby's line coverage says never ran (statements, uncalled `def`s, `else` / `when` / `in` / `rescue` arms). Orion, Le et al., PLDI 2014. |
| `mutators/live.rb` | Semantics-preserving edits to code that runs: identities on locals (`x = [x][0]`, ...) and wrappers that still run a statement once (`if ARGV.size < 100`, `begin ... ensure`, `1.times`, a lambda, ...). Hermes, Sun et al., OOPSLA 2016. |
| `mutators/reorder.rb` | Swap two adjacent definitions of one body (`def`, `class`, `module`, `attr_*`, `alias`, `include` / `prepend` / `extend`, visibility words, constant writes of literals). Exercises when Spinel decides a definition takes effect (its load model). |
| `mutators/rename.rb` | Rename one local, method or class everywhere to a fresh name that collides with C: keywords (`int`, `struct`), libc and macro names (`main`, `errno`, `printf`, `NULL`, `FILE`), the runtime's prefixes (`sp_int`, `lv_x`), very long and non-ASCII names. |
| `mutators/widen.rb` | Widen one value of a built-in call that ran (the receiver, an argument or the answer) so that Spinel compiles it boxed: a local that dead code also assigns `nil`, an element of a mixed Array, a value of a mixed Hash, an ivar, a parameter or a block parameter that dead code also gives a String. `--exhaustive yes` fills the table call x position x path instead of sampling. |
| `mutators/valuse.rb` | Flip whether a statement's value is used, on statements that ran: keep the value of one that was a statement (`emi_u = (S)`, `p emi_u if ARGV.any?`, `$emi_u = (S)`, `[(S)]`, `(S).tap { }`), or drop the value of the last statement of a body (`S; nil`, kept only if CRuby still prints the same). Sites: calls (destructive methods, `[]=`), `\|\|=` / `&&=` / `+=`, multiple assignment, `begin` / `rescue`, `case`, `if`, `while`, `yield`, `super`. Spinel emits different C when a value is needed. Calls on self that declare (`include`, `prepend`, `define_method`, `attr_*`, `private`, ...) are skipped unless `--decl keep`. |
| `mutators/split.rb` | Copy a method defined once (a name no built-in class has) and call the copy from some of its call sites that ran, so each copy sees fewer argument types (the opposite direction of `widen.rb`). `--mode merge` merges methods of one scope with the same parameters and body instead. |
| `mutators/pollute.rb` | Append classes that are never instantiated, with methods named like built-in ones (`=~`, `==`, `each`, `to_s`, `[]`, `+`, ...) or like methods the seed calls. CRuby never calls them; Spinel resolves calls over the whole program partly by name, so they can change how calls on built-in values are compiled. |
| `mutators/safepoint.rb` | Put an allocation in front of an operand that ran: `x.m(a)` -> `x.m((Object.new; a))`, and likewise a receiver, an Array element, a Hash or keyword value. Values and types stay the same; what changes is that a collection may now run while the earlier operands sit in C temporaries. Runs with `--gc-stress yes` unless told otherwise, so a temporary that is not a GC root is freed there. |
| `mutators/indirect.rb` | Make a call that ran an indirect one, with the same receiver, arguments and block: a send with a literal name (`x.m(a)` -> `x.public_send(:m, a)`), a send with a name picked at run time (`x.public_send([:m, :itself][ARGV.size], a)`), or a call through a Method object (`x.method(:m).call(a)`). Sites: named calls, `x[i]` and operators, but not calls that declare (`K.include(M)`). Spinel lowers each along a path of its own. |
| `mutators/ignored_block.rb` | Give a call that ran a block it does not use: `x.m(a) { }`, `{ \|emi_b\| emi_b }`, `{ \|*\| break 9 }` or `x.m(a, &nil)`. Spinel picks a call's lowering partly by whether it has a block, and types it from the block's `break`. |
| `mutators/outline.rb` | Move a call that ran into a helper with this one call site, so its receiver and arguments arrive through a method's parameters, keywords, splat or `...`, a lambda, an object's ivars, or its block through `&b` / `yield` / `b.call`: `x.m(a)` -> `emi_f0(x, a)` with `def emi_f0(emi_r, *emi_a) = emi_r.m(*emi_a)`. Unlike `widen.rb` nothing gets wider, and unlike `indirect.rb` the call keeps its name. `--mode run` moves a run of 1 to 8 statements instead, in a method, a module or an object at the top level, or beside the method that holds it: `x = [v]; y = f(x); p y` -> `def emi_f0(v); x = [v]; y = f(x); y; end; y = emi_f0(v); p y`. |
| `mutators/blockform.rb` | Write a block that ran another way, with the same values and body: `it` / `_1`, `\|(a, b)\|`, more parameters (`\|v, *\|`, `\|v = nil\|`), `\|*a\|`, `next (S)`, `for v in x`, or another iterator (`each_with_index`, `upto`, `flat_map { [S] }`, `!none?`, ...). Spinel compiles most built-in iterators from the shape of the block. |
| `mutators/failcall.rb` | In front of a call that ran, make the same call wrongly and rescue it: too many or too few arguments, a splat of too many, an unknown keyword, a first argument of another kind, or a destructive method on a frozen copy: `x.m(a)` -> `(begin; x.m(a, 9, 9, 9, 9); puts "emi: no error"; rescue StandardError, NotImplementedError; end; x.m(a))`. CRuby raises, so the line never prints; where Spinel misses the check, it does. |
| `mutators/scribble.rb` | Change a value in place where another one must not see it: a first answer of the call (`x.m(a)` -> `(begin; t = (x.m(a)); t.clear; rescue StandardError; end; x.m(a))`), or a copy of the receiver or first argument after the call has answered (`(t = x.dup; v = t.m(a); (begin; t.clear; rescue StandardError; end); v)`). Finds storage that Spinel shares and CRuby does not. |
| `mutators/defform.rb` | Write a definition another way: a method through a module that is included, prepended or reached by `super`, an `alias`, a wrapper that forwards `...`, `define_method`, `return (S)`, `class << self` or `extend`, and `attr_reader` as a plain `def`: `def m(a) S end` -> `module EmiM0; def m(a) S end; end; include EmiM0; def m(...) = super`. Finds hooks and conversions (`each`, `to_ary`, `respond_to_missing?`) that Spinel looks for in one kind of definition only. |
| `mutators/convert.rb` | Hand a call that ran an object that converts to its argument: `x.first(2)` -> `x.first(EmiInt.new(2))` with a `to_int`, and the same with `to_str`, `to_ary`, `to_hash`, `to_proc` behind `&`, or a subclass of String, Array or Hash. Finds conversions that Spinel leaves out or runs at another place. |
| `mutators/sigform.rb` | Write the parameters of a method that ran another way, so that every call still fits: `def m(a, b)` -> `def m(a = nil, b = nil)`, `def m(*emi_r); a, b = emi_r`, `def m(*, a, b)`, `def m(a, b, emi_o = 1)`, `def m(a, b, **emi_k)`, or keywords, with `m(1, 2)` -> `m(a: 1, b: 2)` at every call. Half of the picks are methods that Ruby calls by itself (`===`, `eql?`, `coerce`, `append_features`, ...), which Spinel may look for with the plain signature only. |
| `mutators/inherit.rb` | Give an object a class that answers the same, one step away from the one it had: a singleton class (`o = C.new` -> `o = C.new; def o.emi_own = 0`), an empty child (`C.new` -> `EmiS.new` with `class EmiS < C; end`), or a parent that holds the body, its first half or nothing (`class C < P; S end` -> `class EmiP < P; S end; class C < EmiP; end`). Finds places where `self.class`, class-level ivars and method lookup depend on the exact class. |
| `mutators/decoy.rb` | Give a method that ran another definition of its name, which must lose: one written over at once, aliased or undefined first, an `attr_reader`, or one in an included module, a new parent, class Object or a child: `def m(a) S end` -> `def m(a); :emi_decoy; end; def m(a) S end`. Finds definitions that Spinel puts in effect too early or in the wrong order. |
| `mutators/access.rb` | Reach the same name by another spelling: a constant by `::C`, `Object::C` or `const_get`, its definition by `Object::C = v`, `C \|\|= v` or a multiple assignment, an ivar by `instance_variable_get` / `_set` or `instance_eval { @x }`, a method of self by `self.m`, any call by `x&.m` or `x::m`. Finds names and nils that Spinel gets right in one spelling only. |
| `mutators/visible.rb` | Change who may call a method, where no call minds (`private def m`, `protected :m`, `private :m; public :m`, a private decoy first), or add a call that the visibility must stop: `C.new(a)` -> `(begin; puts "emi: m ran" if (EmiV.new(a).m; true); rescue NoMethodError, NameError, TypeError; end; C.new(a))` with `class EmiV < C; private :m; end`, by `x.m`, `&:m`, `public_method`, `respond_to?`, an operator, a pattern or a Range. CRuby never prints the line; where Spinel misses the check, it does. |

`reorder.rb`, `rename.rb`, `pollute.rb`, `indirect.rb`, `ignored_block.rb`, `outline.rb`, `blockform.rb`,
`failcall.rb`, `scribble.rb`, `defform.rb`, `convert.rb`, `sigform.rb`, `inherit.rb`, `decoy.rb`, `access.rb`
and `visible.rb` are
metamorphic relations rather than EMI in the strict sense (the edit is not tied to the input), but they use the same
driver and the same check: CRuby's output must not change, and then Spinel's must not either.

### How a mutant is checked

The mutators share one driver, `lib/harness.rb`: it picks seeds, builds each one with Spinel and checks it against
`.expected`, checks that CRuby prints the same for each mutant, then builds and runs the mutant with Spinel.

Some counts explain why a run produced no saved cases.

| Count | Meaning |
|---|---|
| `seed_filtered` | The mutator skipped the seed before compiling it. |
| `seed_ruby_mismatch` | Local CRuby timed out or its output differed from `.expected`. Check the Ruby version used to generate the file. Even the formatting of a printed hash can differ. |
| `no_mutant` | The mutator returned no variant for this attempt. |
| `mut_bad` | CRuby printed different output for the mutant, so the driver discarded it. |
| `ok` | The compiled mutant passed the checks. |

Each mutant is kept only if CRuby's output is unchanged. A kept mutant whose Spinel build differs is sorted into a
tier: `wrong` (output differs), `build` (the C does not compile), `crash`, `timeout` or `refused` (Spinel refuses the
program; counted only).

With `--gc-stress yes`, a build that answers right is run once more under Spinel's GC stress
(`SPINEL_GC_STRESS=2 SPINEL_GC_VERIFY=1`: a collection at every allocation, with what it frees poisoned), where it must
print the same and end the same way. If it does not, the tier is `stress_crash` or `stress_wrong`; `stress_timeout` is
counted only. A plain run mostly answers right even when the collector frees an object that is still in use, so this
is what shows a value missing from the GC roots. A seed that fails this run without any mutation is counted as
`seed_stress_crash`, `seed_stress_wrong` or `seed_stress_timeout`, and its mutants get the plain check only.

Each case is written to `OUT/<tier>/<seed>-<n>/`. A run appends its totals to `OUT/summary.tsv`, and one line per seed
(the seed path and what happened to it and to its mutants) to `OUT/seeds.tsv`. `OUT` is `--out DIR`, else `out/<mutator>`
of this checkout, with the mutator's mode where it has one (`out/live-mix`); git ignores `out/`.

## Tools

`tools/` has what prepares a run or works on its output:

| Tool | What it does |
|---|---|
| `tools/recent_fixes.rb` | List Spinel's recent fix commits (they change the compiler or runtime and add `test/*.rb`) and their tests, from a git checkout: `seeds.txt` for seeding a run with the shapes that were just fixed, and `fixes.tsv` mapping each test to its commit and issues. |
| `tools/rails_seeds.rb` | Build seeds from Rails' ActiveSupport tests (a Rails checkout, `--rails`): one program per test method, with the ActiveSupport code it reaches inlined so that the mutators edit Rails' code too, kept when CRuby passes every assertion and Spinel prints the same. Programs Spinel gets wrong without any mutation go to `failing/`. |
| `tools/fix_report.rb` | Per fix commit of `recent_fixes.rb`: whether a mutant of its tests differs on Spinel (the fix did not reach a neighbouring path), with the share of tested fixes that did. Needs the `seeds.tsv` of the run. |
| `tools/reduce.rb` | Reduce the mutant of a case directory to `min.rb` with Spinel's `spinel-reduce`, keeping the kind of difference (the tier, and for `build` the C error message). |
| `tools/campaign.rb` | Update and build Spinel, run every mutator in turn for `--hours`, then triage, reduce and compare what they found. |
| `tools/cause.rb` | Whether a reduced case is only a refusal of a form upstream said on 2026-12-28 it does not support (`hold`) or is to be filed (`file`), with the code that matched. |
| `tools/fingerprint.rb` | The marks that tell a reduced case's cause from another's: how Spinel failed, the edits that make it right while CRuby prints the same, what the builtin calls are made on, and the program's shape. One JSON line per case. |
| `tools/group.rb` | From those lines, the cases most like each case (`--near 5`) or groups of them (`--at`), with the marks they share. A list to check, not a verdict: see [`results/2027-01-01-cause-groups`](results/2027-01-01-cause-groups/README.md). |
| `tools/ledger.rb` | The bugs reported so far with their fingerprints (`ledger/known.jsonl`): `near` shows for each new case the five known bugs and the three new ones most like it, with their programs, to compare by hand; `add` records a filed issue. |
| `tools/open_cap.rb` | The day's cap on the account's open issues upstream: raised by 20 while they are closed as fast as they are filed. |
| `tools/triage.rb` | One line per case of an output directory: the edits and the first difference or C error. |
| `tools/repr_split.rb` | Split the findings of a run of Spinel's own `tools/builtin_row_probe.rb` by the representation of the receiver and the arguments (all typed, a boxed argument, a boxed / nilable / RBS-typed receiver, a nil or wrong-class receiver), as rates per form and a status per op. |
| `tools/repr_twin.rb` | For each finding of such a run with a boxed, nilable or RBS-typed receiver or a boxed argument, run it alone and run its typed twin (the same case with those values typed): a finding whose twin agrees with CRuby is caused by the representation. |

## Usage

`bin/spinel-emi help` lists the commands. Each command runs the matching script in `mutators/` or `tools/` with
the same arguments. For example, `bin/spinel-emi ignored-block` runs `ruby mutators/ignored_block.rb`.
Both `ignored-block` and `ignored_block` work. You can link `bin/spinel-emi` into a directory on `PATH`.

### Running the mutators

The driver looks for the compiler and seeds in the following order.

| Input | Command line | Environment | Default |
|---|---|---|---|
| Compiler | `--spinel PATH` | `SPINEL` | `spinel` on `PATH` |
| Seeds | `--tests GLOB` or `--tests @FILE` | `SPINEL_TESTS` | `test/*.rb` in the compiler's checkout |

Quote a glob so the driver receives it as one argument. In an `@FILE` list, use one path per line.
Relative paths start at the directory containing the list. Each seed needs a matching `.rb.expected` file.

```sh
bundle exec bin/spinel-emi live --tests 'test/fixtures/seeds/*.rb' --mode wrap --out out/live
bundle exec bin/spinel-emi widen --limit 4 --path array --exhaustive yes --mutants 4 --out out/widen
```

`--limit` caps the number of seeds. `--mutants` sets the number of attempts per seed. For mutators that combine
edits, `--edits` caps the edits per mutant. Use `--jobs` to set the number of workers. To repeat a run, keep
the same seeds, options, and `--seed` value. Choose a fresh `--out` directory to keep the results separate.

The first value in each row is the default. Choose one value per option. `delete` uses only the common options.
`safepoint` enables [GC stress](#how-a-mutant-is-checked) by default. Pass `--gc-stress no` to disable it or
`--gc-stress yes` to enable it for another mutator.

| Command | Option | Values |
|---|---|---|
| `access` | `--mode` | `mix`, `const`, `define`, `ivar`, `write`, `self`, `safe` |
| `blockform` | `--mode` | `mix`, `it`, `numbered`, `destructure`, `more`, `rest`, `next`, `for`, `iter` |
| `convert` | `--mode` | `mix`, `int`, `str`, `ary`, `hash`, `proc`, `sub` |
| `decoy` | `--mode` | `mix`, `over`, `again`, `alias`, `undef`, `attr`, `above`, `below` |
| `defform` | `--mode` | `mix`, `module`, `super`, `alias`, `forward`, `block`, `return`, `singleton`, `attr` |
| `failcall` | `--mode` | `mix`, `more`, `splat`, `keyword`, `fewer`, `type`, `frozen` |
| `ignored-block` | `--mode` | `mix`, `empty`, `value`, `break`, `nil` |
| `indirect` | `--mode` | `mix`, `send`, `name`, `method` |
| `inherit` | `--mode` | `mix`, `own`, `child`, `parent`, `half`, `between` |
| `insert` | `--guard` | `if`, `unless`, `modifier`, `while`, `case`, `and`, `each`, `rescue`, `false`, `mix` |
| `insert` | `--payload` | `classic`, `new`, `all` |
| `live` | `--mode` | `mix`, `ident`, `wrap` |
| `outline` | `--mode` | `mix`, `def`, `kw`, `rest`, `forward`, `lambda`, `obj`, `block`, `run` (not in `mix`) |
| `pollute` | `--names` | `mix`, `builtin`, `seed` |
| `rename` | `--kind` | `mix`, `local`, `method`, `class` |
| `reorder` | `--mode` | `mix`, `swap`, `split` |
| `scribble` | `--mode` | `mix`, `answer`, `receiver`, `argument` |
| `sigform` | `--mode` | `mix`, `opt`, `rest`, `post`, `extra`, `copy`, `kw` |
| `split` | `--mode` | `split`, `merge` |
| `valuse` | `--mode` | `mix`, `use`, `discard` |
| `valuse` | `--decl` | `skip`, `keep` |
| `visible` | `--mode` | `mix`, `declare`, `probe` |
| `widen` | `--path` | `mix`, `dead`, `array`, `hash`, `ivar`, `param`, `block` |

With `--warn-widen yes`, the driver recompiles a differing mutant and its seed with Spinel's `--warn-widen`.
If the mutant produces a new warning about a parameter or return type widening to untyped, the driver saves
the case under `widen_<tier>`.

### Running the tools

To check recent fixes, use the Git checkout you built Spinel from. The first command lists the tests added
by each fix. The second runs `widen` on a sample of those tests. The third reports the results by commit.

```sh
bundle exec bin/spinel-emi recent-fixes --repo ~/src/spinel --since 2026-11-01 --out out/recent
bundle exec bin/spinel-emi widen --tests @out/recent/seeds.txt --limit 4 --out out/widen-recent
bundle exec bin/spinel-emi fix-report out/recent/fixes.tsv out/widen-recent
```

Use `triage` to list saved cases. To shrink a case, pass its directory to `reduce`.
For example, `bundle exec bin/spinel-emi reduce out/delete/wrong/foo-0` writes `min.rb` in that directory.

To use Rails tests as seeds, point `--rails` at a Rails checkout.

```sh
bundle exec bin/spinel-emi rails-seeds --rails ~/src/rails --out out/rails-seeds --jobs 8
bundle exec bin/spinel-emi live --tests 'out/rails-seeds/seeds/*.rb' --out out/live-rails
```

`campaign` updates and builds Spinel, runs the mutators for a given time, then triages, reduces and compares the cases.
The [reporting procedure](tools/campaign-report.md) covers verification, duplicate checks, and filing issues.

## Tests and releases

The tests run every script in `mutators/` against the seeds in `test/fixtures/seeds/`. The stand-in compiler runs
the programs with CRuby. Set `FAKE_SPINEL_MODE` to `wrong`, `build`, `crash`, `refuse`, or `widen` to simulate
a failure on a mutant with the `ARGV.size > 99` guard.

[CI](.github/workflows/ci.yml) also builds Spinel's `master` and runs a few mutators against it.
Pushing a tag `vX.Y.Z` starts the [release workflow](.github/workflows/release.yml), which publishes a GitHub
release with a source archive.

## Results

As of 2026-12-22, Yuhi-Sato has filed 1,062 issues on matz/spinel, of which 1,004 are closed (1,000 as completed), and
47 of 62 pull requests are merged. 564 of the issues name EMI or a mutator of this repository in their text; others
came from these tools without saying so, and some from other sources. Bugs these tools found include
[#12768](https://github.com/matz/spinel/issues/12768), [#12798](https://github.com/matz/spinel/issues/12798),
[#12960](https://github.com/matz/spinel/issues/12960) (a compiler segfault) and
[#12975](https://github.com/matz/spinel/issues/12975).
[`results/2026-12-22-upstream-issues`](results/2026-12-22-upstream-issues/README.md) lists every issue and pull
request, with counts by kind of bug. The largest kinds are built-ins called with boxed values (276) and where a
declaration takes effect (219).

Before filing a candidate:

- reduce it (`tools/reduce.rb`),
- check that removing the inserted line (or putting back the deleted one) makes Spinel right again,
- check that the difference is not one of Spinel's documented limitations (`docs/limitations.md`).

Runs and their first-look triage are kept under `results/`, for example
[`results/2026-12-02-recent-fixes`](results/2026-12-02-recent-fixes/README.md) (`widen.rb` and `safepoint.rb` on the
tests of Spinel's fixes since 2026-11-30).
[`results/2026-12-11-array-builtin-row-repr`](results/2026-12-11-array-builtin-row-repr/README.md) splits the Array
findings of Spinel's own `builtin_row_probe` by representation, with `repr_split.rb` and `repr_twin.rb`.
[`results/2026-12-18-valuse-split`](results/2026-12-18-valuse-split/README.md) runs `valuse.rb` and `split.rb` on
3,000 seeds, with the reduced candidates.

## License

MIT. See [LICENSE](LICENSE).

