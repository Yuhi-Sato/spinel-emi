# Reference definitions of eight Array methods: a prototype, measured (2026-12-13)

The question (experiment 2 of the proposal "boxed 経路を基準実装にする"): if `first`, `sort`, `min`, `max`,
`reverse`, `include?`, `join` and `count` get one Ruby definition each, written the way `builtins/enumerable.rb`
writes Enumerable, and the calls that have no right route are sent there, does the probe count for these methods
fall by half, without new mismatches, without boxed slots or more instructions, and without a cost for programs
that do not call them?

## The prototype

`refdef.patch` applies to Spinel master `fae7d552e` (2026-12-13):

- `builtins/enumerable.rb` (+300 lines): seven definitions, and `count_item(item)` for `count(item)` (the
  existing `count`, which serves `count { }`, is left as it is). Every
  comparison goes through `__cmpint`, CRuby's `rb_cmpint`: a comparator block may answer any value, read by its
  sign (`> 0`, `< 0`), and nil cannot order the pair. `min(n)` / `max(n)` port CRuby's `rb_nmin_run` and
  `nmin_filter` (as `__nmin_by` already does for `min_by(n)`). `sort` is a bottom-up merge sort: two elements
  are compared once, as CRuby does; three or more are compared in another order than CRuby's qsort (a
  comparator with side effects would show it; the probe's samples have two elements). Each definition's first
  line raises CRuby's NoMethodError for a nil receiver.
- `src/analyze_desugar.c` (+55): `SPINEL_REFDEF` picks which calls take the definitions, for an Array only.
  `boxed`: a boxed receiver that holds an Array (the call as written for any other class, the arm `rfind`
  uses). `all`: every Array receiver. Unset: no call (the definitions are there, and reach no C). A
  `count` call with one argument has its site's copy made from `count_item` (in the step that picks the copy
  by the call's name, as `detect` takes `find`'s), under `SPINEL_REFDEF` only.
- `src/analyze.c` (+10): `max(n) { }` and `min(n) { }` are lowered early onto `sort { }`, before the receiver
  is typed. Under `SPINEL_REFDEF` that lowering is skipped for a receiver that is boxed, an Array, or not typed
  yet, so these calls take the definition in either mode (they have no emitter).
- `src/boot_tables.inc`: regenerated (`make boot-tables-regen`). Without it the new names are not on the list
  of builtin names, the definitions are analyzed as program methods, and every program is refused.

## Probe

`ruby tools/builtin_row_probe.rb --ops '^Array#(first|sort|min|max|reverse|include\?|join|count)/' --no-reduce
--no-confirm --jobs 6`, default strength and seed: 476 cases of 13 ops. CRuby 4.0.10, macOS arm64.

| Build | Calls sent to the definitions | Findings | Fixed | New |
|---|---|---|---|---|
| master `fae7d552e` | none (no definitions) | 51 (46 wrong, 5 refused) | | |
| prototype, unset | none (definitions present) | 51 | 0 | 0 |
| prototype, `boxed` | a boxed Array; `max(n) { }` / `min(n) { }` on any Array | 14 | 37 | 0 |
| prototype, `all` | every Array | 8 | 43 | 0 |

`findings.tsv` lists each build's findings (build, case header, label); `compare.rb BASE DIR...` compares the
probe output directories.

On master, 41 of the 51 are `min`, `max` and `sort`, and 39 of those have a comparator block with a rest
parameter (`{ |*b| ...; b[0] }`), which gets nil instead of the pair it compares (still so on 544649076f:
matz/spinel#15013). Writing `__cmpint` turned up a second one: a comparator answer that is no number (a String,
an Array, a Symbol, true) makes CRuby raise and Spinel answer the natural order (matz/spinel#15014). `first`,
`reverse` and `include?` had none.

Left under `boxed`: 10 typed receivers, which that mode does not touch (4 refusals of `count(a, b) { |*b| }` by
`count`'s lowering, 2 spurious TypeErrors of `min(nil)` / `max(nil)`, 4 comparator answers that are Arrays).
Left under `all`: `count` with two arguments, 5 (`count_item` takes the one-argument form only), and 3 in the
as-written arm, for a boxed value that is no Array or a nil: a boxed Integer's `join(1)` raises TypeError before
NoMethodError, a Complex separator is refused, a nil's `join(1)` raises TypeError.

### Problems met on the way

- The first `all` run had 23 new findings, every one on a typed Array that may be nil (`nilable`, an RBS
  `T?`): the definition ran on nil and raised NoMethodError for `each` or `__min1`, or a TypeError of its
  argument, where CRuby raises "undefined method 'min' for nil". Sending such receivers through the boxed
  dispatch's arms answered nil wrongly (its as-written arm returned `[]`); keeping their route broke the
  consistency with the skipped lowering. The nil check as each definition's first line took the 23 to 0.
- The first version gave the existing `count` the item form (`def count(*args)`). No probe case moved, but the
  corpus comparison showed every `count { }` on a typed Array paying for it with the variable unset: its copy
  gained a `sp_PolyArray *` for `args`, a boxed `item` and the arity check (`bm_life`: 253 lines of its C). The
  item form moved to `count_item`, a copy picked for `count` with one argument, and the measurements below are
  of that version.

## Cost

### optcarrot

`optcarrot.sh`: `build/optcarrot-single.rb` to C with `--int-overflow=wrap --no-line-map` (the optcarrot leg's
flags), built with the leg's `cc` flags, run three times under `/usr/bin/time -l` (instructions retired).

| Build | C lines | Instructions (3 runs, ×10⁸) | checksum 59662 |
|---|---|---|---|
| master | 12,252 | 25.04 / 24.96 / 24.97 | yes |
| prototype, unset | 12,252 (0 lines differ) | 25.03 / 24.98 / 24.98 | yes |
| prototype, `boxed` | 12,252 (0 lines differ) | 25.03 / 25.03 / 25.08 | yes |
| prototype, `all` | 16,184 | 25.15 / 24.99 / 24.99 | yes |

optcarrot calls the eight names 12 times; under `all` their copies add 32% to the C and nothing measurable to
the run: the unset and `boxed` builds compile the same C as master, so their spread (25.03 to 25.08) is the
noise of the measure.

### The corpus

`tools/gate_costs.sh` reported "0 whose C differs" for every mode, which is wrong: it runs each compile under
`timeout 120`, and this Mac has no `timeout`, so every compile failed and was dropped. `cdiff.sh` does the same
comparison without it: each of the 15,320 programs (benchmark/, packages/*/test/, test/, optcarrot) to C with
master and with the prototype unset, `boxed` and `all`, recording the exit, the CPU seconds and the C lines.
Master's C names its own tree's files (`build/costref/<sha>/packages/...`); `cdiff3.sh` compares again the 3,087
programs whose C differed, with both trees' paths cut, a 90-second CPU cap per compile, and the diffs kept.

**Compile work.** `wcount.sh` counts `build/spinel-work`'s work for a sample of 3,720 programs (benchmark/ and
packages/*/test/ whole, every fifth of test/, optcarrot):

| | unset | `boxed` | `all` |
|---|---|---|---|
| total work against master | +57% | +67% | +111% |
| programs within 1% of master | 58% | 58% | 58% |
| programs at 1.5x or more | 945 (25%) | 968 | 1,022 |
| programs at 5x or more | 310 (8%) | 317 | 335 |

By part (unset): test/ +95%, packages +53%, benchmark +8%, optcarrot +59% (its compile: 0.67 to 1.09 CPU
seconds, though its C is the same). The CPU seconds of the full corpus run agree (unset +47% over the programs
that take 0.2 s or more on master, where programs whose C is the same moved 5%), but they wander with the core
a compile lands on, and the work count does not.

`make scale-test` (`scale.sh`): master stops at a check that fails on this Mac too (`elab_version_met`, "asked
superlinearly"); up to there every ratio of the unset build is master's within 0.01 (the asymmetric mixin DAG's
base moved from 0.92 to 4.32 million units, a constant), and so is every ratio of `boxed`. The growth with the
program's size is unchanged; what is added is about the same amount per program. `all` is the exception: "work at
4x the program" rises from master's 4.80x to 5.38x (limit 5.40), and the same compiled to C from 4.76x to 5.34x.

**Refusals.** Of the programs master compiles, the unset build refuses 3, `boxed` 5, `all` 12:

- unset: `block_arg_safe_nav_reopened_to_proc.rb` and `block_arg_to_proc_conditional_call.rb` (an implicit
  `to_proc` of a value only the run time knows, where the program reopens `to_proc`), and
  `class_body_macro_after_an_own_load_beside_comparable.rb` (`define_method` with a non-literal name).
- `boxed`: those two last, `user_join_on_block_param.rb` and `user_pack_join_block_param.rb` (the prototype's
  `join` refuses `out << sep` for a separator of a user class: a flaw of the prototype), and
  `method_missing_rest_forward_poly_call_recv.rb`, which master compiles in 0.94 s and the prototype had not
  finished at the 60-second CPU cap (a `method_missing` that forwards with `__send__(m, *a, &b)`: a reduced form
  costs 0.57 million units on master, 5.3 million unset, 7.2 million `boxed`).
- `all`: those, five sqlite3 tests (`sqlite3_basic.rb`: `define_method` with `&` of a non-literal block in
  sqlite3/database.rb; the other four not read),
  `typed_array_include_reopened_eq.rb` (`super` in a reopened `==`), `issue_3318_lazy_each_cons_chain.rb`.

**The C.** With both trees' paths cut, the C differs from master's in 1,810 of the 15,320 programs unset (12%),
2,152 under `boxed`, 3,057 under `all`. `classify2.rb` sorts the unset build's diffs:

- 925 only add a Bignum literal table that nothing reads (6 lines: `sp_bigl` of "1", "0", "2"). The integer
  literals of the new definitions are kept in it under the default `--int-overflow=promote`; optcarrot's leg
  compiles with `wrap` and has none.
- 176 differ only in the numbers and hashes of generated names.
- 709 differ otherwise. The most frequent change is functions that lose `SP_ALWAYS_INLINE` (Set's
  `sp_Set__set_set` in 117 programs, the `inspect` of Set, of a generic object and of BufferedIO in 56 to 73).
  Others are GC-frame slots in another order and the longer name tables of programs that send by a computed name.

**Slots.** `repr.sh` runs `tools/repr_diff.sh` (`--dump-repr`) with master and the `boxed` build over the 2,178
programs whose `boxed` C differs. 203 slots that exist on master became boxed, in 80 programs (and 18 became String
buffers, 21 left a by-value layout):

- 106 are `StringIO#each_line`'s `sep`, `chomp` and `s`, in 36 programs; the cause is not read.
- Most of the others are in the blocks and copies around calls of the eight names: a comparator's `y` in
  `sort_proc_forward.rb` (a block also sent to a definition, which yields the boxed elements), the element local
  `x` of `count`'s copies in `builtins_count.rb`.

The unset build sends no call to the definitions, yet `repr-none.sh` (master against it, over the 709 programs
of its "otherwise" diffs) finds 31 slots that became boxed, in 18 programs: OpenSSL Digest's `update`,
`Set#superset?`, a user's `==` and others. A call that is not sent to a definition still gets a copy of it, and
the copy takes part in the typing. In `tiny/widen.rb` the copy of `include?` for `a.include?(2)`, `a` a mixed
Array, compares the boxed elements with `x == obj`, and `Val#==`'s `o` goes from Integer to boxed; the call
itself is answered by the emitter, and the copy is not used:

```ruby
class Val
  def initialize(x); @x = x; end
  def ==(o); @x == o; end
end
p Val.new(1) == 1
a = [1, "a"]
p a.include?(2)
```

### Why compiling costs more: what a mention of the names loads

`build/spinel-work` counts the node-table work of a compile (the measure `make scale-test` uses), the same on
every run. One-line programs:

| Program | master | prototype, unset | unset, no copies for the eight names |
|---|---|---|---|
| `p 1` | 46,857 | 46,923 | 46,923 |
| `p %w[b a].sort` | 67,449 | 4,646,527 | 3,246,938 |
| `p "ab".reverse` | 65,600 | 3,404,872 | 3,237,104 |
| `p [3, 1].min` | 68,311 | 10,347,254 | 3,247,816 |
| `x.sort` four times | 134,779 | 8,741,749 | 3,322,259 |
| `p [1, 2].find { \|x\| x > 1 }` | 2,587,555 | 3,752,166 | 3,752,229 |
| `p [1, 2].tally` | 2,850,192 | 4,122,862 | 4,122,967 |

(The last column is `refdef-no-copies.patch`, built in a second tree: with the variable unset, a call of the eight
names makes no copy of a definition at all.) In CPU time the one-line programs went from 8 ms to 20-36 ms a compile.

Three costs add up:

1. A program that names any of builtins/enumerable.rb's methods analyzes the whole file's definitions: master
   pays about 2.5 million for `find` or `tally`. The prototype adds names that nearly every program uses (`first`,
   `sort`, `join`, `include?`, `reverse`, `min`, `max`), on any receiver (`"ab".reverse`), so programs that paid
   nothing pay it now.
2. The file grew by 300 lines, and every program that loads it pays about 45% more (`find`: 2.59 to 3.75 million).
3. Every call of the eight names gets a copy of its definition (and the copies of the helpers it calls) before
   the receiver is typed, whether the call is sent there or not: `min` with its `__min1`, `__nmin`,
   `__nmin_cut`, `__msort_of` and `__cmpint` costs about 7 million more at one call site.

The proposal's line "呼ばれた定義だけを取り込む今の方式を保ち" assumed only called definitions are taken in. The
measure shows that a mention of a name takes in the whole file, and copies at every call of the name.

## Verdict

| The proposal's condition | Measured | Met |
|---|---|---|
| half or more of the mismatches are limited to forms other than typed | experiment 1's twin check, for these eight methods: of 45 wrong answers (nil and other-class receivers left out), 3 (7%) have a typed twin that answers right; the rest are wrong on a typed receiver too | no |
| the probe count for the eight falls by half or more | 51 to 14 (`boxed`) and 8 (`all`), no new finding | yes |
| no slot becomes boxed, no more instructions | optcarrot: the `boxed` C is master's, `all` within the noise. Corpus: 203 slots became boxed under `boxed` | optcarrot yes, corpus no |
| no difference for programs that do not call the methods | unset: compile work +57%, the C differs in 1,810 programs, 31 slots became boxed in 18, 3 programs newly refused | no |

What was fixed is mostly not a duplicate's error. 39 of master's 51 findings are the rest-parameter comparator
(matz/spinel#15013), on every form of receiver: for `min` and `max`, 8 of the 18 typed cases and 30 of the 56
boxed, nilable or RBS cases are wrong, about the same rate. That is the first of the proposal's falsifying
observations ("probe の不一致が、typed の受け手と boxed の受け手で同じ割合で起きている"). The definitions fix it
because their comparison goes through Spinel's general yield, which hands `|*b|` the pair; a fix of the shared
emitter would fix typed and boxed receivers alike. Of the 37 that `boxed` fixed, 2 are caused by the representation
(`join(1)` on a nilable and on a boxed receiver).

No proposal goes to matz/spinel. Observed: the first falsifying observation, and the risk "コンパイル時間が延びる",
whose remedy assumed that only called definitions are taken in. Not observed: the second falsifying observation
(more instructions), on optcarrot.

Next, if this comes back: measure the eight again, with the twin check, on a master that has #15013 and #15014
fixed; and before any bundle of reference definitions, change how builtins are taken in (analyze only the
definitions a call can reach, and copy only for the calls sent to them), a change of its own that would also
lighten master's programs that name `find` or `tally`.

## Files

The scripts ran from a scratch directory, `X` in them (`./exp2` by default); the prototype tree was
`~/spinel-bughunt/spinel-exp2` (`refdef.patch` on `fae7d552e`), and master's compiler the one `tools/gate_costs.sh`
builds under `build/costref/<sha>/`.

| File | What it holds |
|---|---|
| `refdef.patch` | the prototype |
| `refdef-no-copies.patch` | the variant of the one-line table's last column |
| `findings.tsv`, `compare.rb` | the probe findings of each build, and the comparison of probe directories |
| `optcarrot.sh` | the optcarrot measure |
| `cdiff.sh`, `cdiff-analyze.rb` | the full corpus run (exit, CPU seconds, C lines of four builds) |
| `cdiff3.sh`, `c-diff.tsv`, `classify2.rb` | the rerun of the 3,087 programs with paths cut, its table (path, mentions of the eight names, then per build: exit, CPU, C lines, diff lines), and the classification of the diffs |
| `wcount.sh`, `work-counts.tsv`, `wanalyze.rb` | the work counts (path, then master, unset, `boxed`, `all`) |
| `repr.sh`, `repr-none.sh`, `repr-boxed-became-boxed.txt`, `repr-none-became-boxed.txt` | `tools/repr_diff.sh` over the programs whose C differs, and the slots that became boxed under `boxed` and unset |
| `scale.sh`, `scale-test.txt` | `make scale-test` of each build: every ratio line and the failing check |
| `tiny/` | the one-line programs, and `widen.rb` |
