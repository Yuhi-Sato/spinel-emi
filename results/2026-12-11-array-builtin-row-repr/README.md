# Array builtins on boxed receivers: Spinel's builtin_row_probe split by representation (2026-12-11, Spinel 38b0260be)

Spinel master `38b0260be`, macOS arm64, Apple clang 21.0.0, CRuby 4.0.10. Tools from this repository at `eb39afa`.

The question: when an Array builtin answers differently from CRuby, is it because the receiver or an argument is held
in another representation (boxed, nilable, through an RBS `T?` identity) than a typed local? If most differences were
of that kind, one Ruby definition per method that every representation reaches would remove them; if most show on a
typed receiver too, they are differences in the method itself.

```sh
# in the Spinel tree: every Array op, pairwise, without reduction or confirmation (2 min 24 s at --jobs 6)
ruby tools/builtin_row_probe.rb --ops '^Array#' --no-reduce --no-confirm --jobs 6
# here
ruby tools/repr_split.rb SPINEL build/builtin-row-probe '^Array#' --tsv ops    # ops-wrong.tsv, ops-refused.tsv
ruby tools/repr_twin.rb SPINEL build/builtin-row-probe '^Array#' --out twin --jobs 6   # twins.tsv (4 min 29 s)
```

## Result

A little over a third of the confirmed wrong answers are caused by the representation, and four in five of those are
one shape: a block given to a method that takes none, on a boxed receiver.

The probe made 8,284 cases for 219 Array ops: 682 answered wrong (8.2%) and 129 were refused. Cases whose receiver is
nil or a value of another class (the call must raise NoMethodError) are left out below: 284 wrong and 47 refused. They
test the dispatch on a boxed value, not the method, and have no typed twin.

| Form of the case | Cases | Wrong | Rate | Twin agrees with CRuby (form) | Twin wrong too | Right when run alone |
|---|---|---|---|---|---|---|
| all typed | 862 | 55 | 6.4% | (no twin) | 52 | 3 |
| typed receiver, boxed argument | 248 | 13 | 5.2% | 0 | 13 | 0 |
| boxed, nilable or RBS-typed receiver | 3,130 | 330 | 10.5% | 145 | 179 | 6 |

Of the 389 wrong answers confirmed alone, 145 (37%) are caused by the representation and 244 (63%) answer wrong on a
typed receiver too. By op: 43 ops answer wrong only in a representation form, 42 also on a typed receiver.
`twins.tsv` has one line per case. The nine cases right when run alone are `shuffle`, `shuffle!` and `sample`, whose
answers are random draws.

The rate by the receiver's form, all factors mixed:

| Receiver | Cases | Wrong | Rate |
|---|---|---|---|
| typed | 1,110 | 68 | 6.1% |
| boxed (read out of a mixed Array) | 1,010 | 129 | 12.8% |
| nilable (`k == 0 ? v : nil`) | 1,031 | 136 | 13.2% |
| through an RBS `T?` identity | 1,089 | 65 | 6.0% |
| boxed nil, nilable nil, RBS nil | 3,051 | 236 | 7.7% |
| boxed value of another class | 993 | 48 | 4.8% |

## The representation-caused differences

| Call shape (against the baseline call CRuby answers) | Cases | What Spinel does on the boxed receiver |
|---|---|---|
| a block given to a method that takes none | 118 | NoMethodError (109), C that does not build: `'break' statement not in loop or switch statement` (6), no ArgumentError for a wrong count (2), another raise (1) |
| no block given to a method that takes one | 22 | NoMethodError |
| the baseline's block, one argument too many or too few | 5 | NoMethodError instead of ArgumentError |

The first row spans `pop`, `shift`, `rotate!`, `fetch_values`, `flatten!`, `[]`, `assoc`, `rassoc`, `delete_at`,
`slice!`, `sample` and others. On a typed Array these calls ignore the block, as CRuby does. Reduced:

```ruby
a = [[1.5, 2.5], :x][ARGV.size]   # boxed: read out of a mixed Array
p a.pop { }                       # CRuby: 2.5; Spinel 38b0260be: undefined method 'pop' for an instance of Array (NoMethodError)
```

The same shape was fixed for `prepend` and `concat` alone in matz/spinel#12799 (one row each of the boxed-receiver
face table changed from "no block" to "either"); `pop` and the others are served by other lists of names and still
fail.

## The differences on a typed receiver too

The 244 cases span 42 ops. The most frequent is `chain` (78 cases): on a typed Array too, `[1, 2, 3].chain { }`
raises NoMethodError where CRuby ignores the block, the same shape as the boxed `pop` above. Then `min` and `max` (a
`nil` count under `--int-overflow=promote` raises TypeError, a wrong count raises another class than CRuby's),
`to_set`, `chunk`, `lazy`, `bsearch_index`, `tally`, `rindex`, `each_entry` and `each_with_index`.

## Refusals

All 82 refusals outside the nil and other-class receivers are one refusal, "a block splat parameter": the probe's
block is `{ |*b| ... }`, and 34 ops (`each_slice`, `each_cons`, `max_by`, `find_index`, `sum`, `count`, ...) refuse it
on a typed receiver as on a boxed one. None depends on the representation.

## Limits

- Pairwise covering: a case changes several factors at once, and an op marked "form only" in `ops-wrong.tsv` may go
  wrong on a typed receiver in a case the array did not make. The twins settle it case by case, not op by op.
- The run took a difference in a program of 50 cases as each case's own (`--no-confirm`); `repr_twin.rb` ran every
  case alone, which is where the nine random draws dropped out.
- Array only. The probe's own description says about four cases in ten differ across all 1,158 ops on master; Array's
  8.2% is well below that.
