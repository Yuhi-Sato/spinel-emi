# The count guard for a boxed receiver: three changes, measured (2026-12-12)

The question: [2026-12-12-builtin-row-repr-all](../2026-12-12-builtin-row-repr-all/) found 1,366 cases on
Spinel 38b0260be where a boxed receiver raised NoMethodError and CRuby raises ArgumentError for a wrong argument
count. Where does Spinel decide this? How many cases do three changes at that place fix, and do they break
anything?

The place is the count guard for a boxed receiver: `emit_poly_arity_guard` and `poly_arity_rows` in
`src/codegen_call.c`. It raises CRuby's ArgumentError before the dispatch, but only in two conditions:

- the receiver's class is on its list: String, Integer, Float, Symbol, Array, Hash, Range of Integers, nil, true
  and a program's objects;
- every listed class that has the method refuses the count.

Every other call falls to the dispatch. The dispatch has no arm for a count the receiver's own class refuses, so
it raises NoMethodError.

| Group (38b0260be) | Cases | Cause |
|---|---|---|
| A: the class is not on the list | 1,259 | Rational, Time, Complex, Regexp, Enumerator, MatchData, File, Method, Proc, Queue, Mutex, Range of Strings or Floats |
| B: a listed class, and another class takes the count | 35 | Hash#count and #delete beside String#count, String#chr beside Integer#chr, and the like |
| C: case-mapping options with a block | 72 | Not the count: `downcase(7, :ascii) { }` on a boxed Symbol falls through the list of names that ignore a block (the family of matz/spinel#14781). Left out of these changes. |

## The changes

Three stacked PRs on matz/spinel, each building on the one before. A PR from a fork can only target master, so
each also shows the commits of the ones before it.

1. [matz/spinel#14882](https://github.com/matz/spinel/pull/14882) (`boxed-arity-partial`): the guard raises for
   the classes that refuse the count, also when another class takes it, and leaves the other classes to the
   dispatch. A call that an emitter re-enters under another name keeps the old rule: a boxed `slice` with two
   arguments re-enters its String, Symbol and Array side as `[]`.
2. [matz/spinel#14883](https://github.com/matz/spinel/pull/14883) (`boxed-arity-builtins`): Time, Rational,
   Complex, Regexp, MatchData, Enumerator, Method, Proc, Queue and Mutex join the list, and Range's test takes
   every kind of Range. Two methods need special handling:
   - Queue's `<<` and `enq` get two rows, one for a SizedQueue and one for a plain Queue. `push` stays with the
     dispatch, which counts it at run time.
   - Range#last keeps the test for a Range of Integers.

   The new classes only add rows beside a class that takes the count. Whether every class refuses the count is
   still decided by the old list, because that answer types the call.
3. [matz/spinel#14884](https://github.com/matz/spinel/pull/14884) (`boxed-arity-file`): File joins the list on
   the same terms. Its test is `sp_poly_io_owns`, without a File::Stat.

## How it was measured

macOS arm64, Apple clang 21.0.0, CRuby 4.0.10. The base tree is Spinel `0a9dd0f77`: master `d93406d4f` with
the change of matz/spinel#14781. Each stage is that tree plus the PR's cumulative diff against master
`fc2791744`, the branches' base at the time. The diffs applied without conflict. The branches were then rebased
onto master `a93fdcb7c`, also without conflict, and upstream's gate ran on the third: 15,069 corpus tests pass,
and the failures were all this machine's (two tests stopped by the clock limit under load, diff-test's 1 s
timeout, signal-default-test's missing `timeout` command). They went out on master `377c2aebd`, where the corpus
tests that mention ArgumentError pass on each of the three branches.

```sh
# one copy of the tree per stage (before, pr1, pr2, pr3), each built with make
./run.sh "$TREE" "$OUT/<stage>"                        # 22 families, every op; about 17 min alone
ruby compare.rb --skip-random "$OUT/before" "$OUT/pr1"  # and pr1 -> pr2, pr2 -> pr3
```

`--skip-random` leaves out Array#sample, #shuffle and #shuffle!. Their answers are random draws, so their
findings change from run to run, on an unchanged tree too. `changes.tsv` has one line for each case that one
stage changed. `remaining.tsv` lists the ArgumentError→NoMethodError cases left after the third stage.

## Result

| Stage | Findings | Fixed | New | Changed |
|---|---|---|---|---|
| before | 4,939 | | | |
| PR 1 | 4,883 | 56 | 0 | 0 |
| PR 1 + 2 | 3,673 | 1,210 | 0 | 1 |
| PR 1 + 2 + 3 | 3,607 | 66 | 0 | 0 |

Before the changes, 1,420 findings were ArgumentError→NoMethodError. After all three, 119 are left.

- **PR 1** fixed Hash 25, Array 12, Symbol 9, String 5, MatchData 4 and Integer 1. Some of these had raised
  TypeError, or had not raised at all, where CRuby raises ArgumentError.
- **PR 2** fixed Rational 324, Time 207, Complex 187, Enumerator 115, Regexp 108, MatchData 73, Method 51,
  Queue 40, Proc 39, Range of Strings 27, Range of Floats 23 and Mutex 16.
- **PR 3** fixed File 66.

The one changed case is `Queue#<<` with an extra argument, on a nilable receiver with a block. It had not raised.
It now raises CRuby's ArgumentError, but before it evaluates the arguments. That ordering is the guard's own
limitation, which its comment states. The base shows the same order on `Array#<<` (case 5866).

## Found on the way

The probe found three problems in the first drafts of these changes, and upstream's gate a fourth. All four were
fixed before the PRs went out:

- **PR 1's guard ran inside slice's re-entry as `[]`.** It applied Hash#[]'s count, one argument, so
  `slice(:a, :b)` on a boxed Hash raised ArgumentError. It also read the receiver from a temporary that was not
  yet set, so `slice(1, 2)` on a boxed String answered from another object: 22 new findings.
- **One TyKind stands for both Queue and SizedQueue.** For `push`, `<<` and `enq` the arity table holds
  SizedQueue's counts, so a plain Queue said "expected 1..2": 7 new findings and 14 changed. A later draft raised
  for `push` before evaluating its arguments: 1 new finding.
- **CRuby's Range#last counts its own arguments only between Integers.** Any other Range is first converted to
  an Array, which raises TypeError for a Float range, and Array#last then counts the arguments ("0..1"): 1
  changed finding.
- **The new classes also changed whether every class refuses a count.** That answer types the call, so counting
  them there changed types the probe does not look at. Proc#[] takes any count, so `x[]` on a boxed value lost
  its type: a Proc's answer was read as nil, and a Class value's `[]` raised NoMethodError. File, the one class
  on the list with IO's names, typed `x.send(:sync=)` on a boxed IO as boxed while the IO arm answers an
  Integer, and the C did not compile. Two corpus tests and `boxed-arms-check` failed. The fix leaves the new
  classes out of that answer. The probe gives the same results after the fix as before it.

After the PRs went out, CodeRabbit's review of PR 2 found a fifth. The probe could not see it, because its Method
family builds only bound Methods:

- **An UnboundMethod shares Method's runtime id.** The Method test matched it too, so on a boxed UnboundMethod
  `receiver(1)`, `unbind(1)`, `curry(1, 2, 3)` and `to_proc(1)` raised ArgumentError where CRuby raises
  NoMethodError: UnboundMethod has none of those methods. The fix (9fa9b3e73 on PR 2, merged into PR 3) leaves an
  unbound one out of the Method test. The arity table has no UnboundMethod rows, so its calls go to the dispatch
  as before.

## What is left (remaining.tsv, 119)

| Op | Cases | Note |
|---|---|---|
| Symbol and String upcase, downcase, capitalize, swapcase | 72 | group C: options with a block; fixed by matz/spinel#14940 (merged 2026-12-12) |
| Proc#=== | 16 | |
| File#sysseek, File#chmod | 10 | |
| Enumerator#to_a, #entries | 6 | |
| String#bytesplice | 5 | |
| Exception#result, #receiver, #key | 4 | the guard leaves exceptions to the dispatch |
| String#match | 2 | |
| String#partition, Range(String)#last, Hash#to_h, Array#to_h | 4 | Range#last: see above |

Group C is not the count guard. The four rows for a boxed receiver's case mappings with options refused a block
(`BF_NONE` in `src/builtin_ops.c`), so the call went to the dispatch, which raised NoMethodError. The rows without
options already accept one. [matz/spinel#14940](https://github.com/matz/spinel/pull/14940) makes the four rows
`BF_ANY`. The probe ran every String and Symbol op (9,614 cases) on master 485d5505b, with and without the
change:

- 88 cases are fixed: all 72 of group C, plus 16 where CRuby answers and Spinel raised NoMethodError.
- No case is new or changed.

The 20 case-mapping findings left were there before the change: `upcase!` and the others on a nil receiver, where
Spinel raises ArgumentError and CRuby raises NoMethodError.

[matz/spinel#15012](https://github.com/matz/spinel/pull/15012) fixes them. The call is emitted behind `sp_case_opts_check` (`emit_case_opts_guard` in `src/codegen_call.c`),
which raised for a bad option whatever the receiver was. Where Spinel holds the receiver in a temp (one read out
of an Array, or a computed one with a block), the receiver's nil check comes after that check. The check now
returns on a nil receiver, after the arguments have run, and the call raises NoMethodError. The forms without `!`
failed the same way (`[r][0].upcase(7)`), though the probe found none of them; the PR's test covers them.
The probe ran every String and Symbol op (9,614 cases) on master f6560557f, with and without the change:

- 20 cases are fixed, the same 20 by id.
- No case is new or changed.

Upstream's gate ran here on the PR's branch (`make -k -j8 gate`, 2 h 15 min): 15,225 corpus tests pass, none
fail. `signal-default-test` failed, as it always does on this Mac (no `timeout` command). `diff-test`'s
`--timeout 1` case failed once, then passed three times out of three when run alone. Merged with master
07b5a2e7c3, the new test and the 899 corpus tests that use a case mapping pass. The PR left draft on 2026-12-13.
