# Every other builtin family on boxed receivers: builtin_row_probe split by representation (2026-12-12, Spinel 38b0260be)

The method of `results/2026-12-11-array-builtin-row-repr`, run on the 21 receiver families the probe has besides
Array (1,141 ops). Spinel master `38b0260be`, macOS arm64, Apple clang 21.0.0, CRuby 4.0.10. Tools from this
repository at `311a452`.

```sh
# one run per family, re the family's own (^Hash#, ^Range\(String\)#, ...): 1 h 54 min for the 21 at --jobs 6
# in the Spinel tree
ruby tools/builtin_row_probe.rb --ops "$re" --no-reduce --no-confirm --jobs 6 --out "$out/probe"
# here
ruby tools/repr_split.rb SPINEL "$out/probe" "$re" --tsv "$out/ops"
ruby tools/repr_twin.rb SPINEL "$out/probe" "$re" --out "$out/twin" --jobs 6
```

`twins.tsv`, `ops-wrong.tsv` and `ops-refused.tsv` are the families' files one after another (one header);
`families.tsv` is the table below.

## Result

On Array, a little over a third of the confirmed wrong answers were caused by the representation. Over the other
families it is two thirds: 1,941 of 2,986 (65%). On a boxed, nilable or RBS-typed receiver the wrong rate is 22.1%
(2,676 of 12,134), against 5.1% (152 of 2,973) with every value typed, and 1,923 of those 2,676 answer right on a typed
receiver.

But almost none of them is a wrong value. 1,520 of the 1,923 raise where CRuby raises, another class or message:
1,366 are NoMethodError where CRuby raises ArgumentError for a wrong argument count, 112 NoMethodError where it
raises TypeError. Only 38 are in the op's own call shape (the argument count and block of its row); the rest give
one argument too many or too few, or add or drop the block.

```ruby
t = [Time.at(0).utc, :x][ARGV.size]   # boxed: read out of a mixed Array
t.year(1)                             # CRuby: ArgumentError; Spinel 38b0260be: NoMethodError (undefined method 'year')
r = [Rational(1, 3), :x][ARGV.size]
r.round(1, 2, 3)                      # CRuby: ArgumentError; Spinel: NoMethodError
p t.year, r.round(1)                  # both: 1970, (3/10)
```

Without the representation-caused cases, the boxed-receiver wrong rate is 6.2% (753 of 12,134), against 5.1% typed.

| Family | Ops | All typed: cases | wrong | rate | Value receiver: cases | wrong | rate | Representation-caused | Typed too |
|---|---|---|---|---|---|---|---|---|---|
| Array (2026-12-11) | 219 | 862 | 55 | 6.4% | 3,130 | 330 | 10.5% | 145 (44%) | 179 |
| Hash | 173 | 694 | 61 | 8.8% | 2,436 | 349 | 14.3% | 99 (28%) | 250 |
| String | 239 | 487 | 19 | 3.9% | 2,995 | 335 | 11.2% | 136 (41%) | 199 |
| Time | 63 | 137 | 1 | 0.7% | 497 | 379 | 76.3% | 374 (99%) | 5 |
| Rational | 70 | 167 | 7 | 4.2% | 703 | 373 | 53.1% | 346 (93%) | 27 |
| File | 89 | 224 | 21 | 9.4% | 1,031 | 201 | 19.5% | 83 (41%) | 118 |
| Complex | 41 | 96 | 0 | 0.0% | 372 | 196 | 52.7% | 196 (100%) | 0 |
| Regexp | 26 | 58 | 1 | 1.7% | 250 | 148 | 59.2% | 134 (91%) | 14 |
| Enumerator | 44 | 130 | 19 | 14.6% | 260 | 130 | 50.0% | 111 (85%) | 19 |
| Symbol | 52 | 111 | 1 | 0.9% | 615 | 92 | 15.0% | 90 (98%) | 2 |
| Proc | 18 | 48 | 7 | 14.6% | 113 | 86 | 76.1% | 41 (48%) | 45 |
| Integer | 98 | 234 | 7 | 3.0% | 970 | 82 | 8.5% | 24 (29%) | 58 |
| MatchData | 33 | 105 | 0 | 0.0% | 234 | 79 | 33.8% | 79 (100%) | 0 |
| Queue | 20 | 58 | 0 | 0.0% | 134 | 69 | 51.5% | 69 (100%) | 0 |
| Method | 17 | 43 | 1 | 2.3% | 95 | 59 | 62.1% | 55 (93%) | 4 |
| Range(String) | 46 | 111 | 5 | 4.5% | 467 | 49 | 10.5% | 44 (90%) | 5 |
| Range(Float) | 34 | 81 | 1 | 1.2% | 341 | 24 | 7.0% | 23 (96%) | 1 |
| Mutex | 8 | 16 | 0 | 0.0% | 32 | 16 | 50.0% | 16 (100%) | 0 |
| Exception | 8 | 32 | 1 | 3.1% | 64 | 6 | 9.4% | 0 | 6 |
| Float | 57 | 131 | 0 | 0.0% | 495 | 3 | 0.6% | 3 (100%) | 0 |
| Range | 4 | 8 | 0 | 0.0% | 24 | 0 | 0.0% | 0 | 0 |
| Random | 1 | 2 | 0 | 0.0% | 6 | 0 | 0.0% | 0 | 0 |
| The 21 besides Array | 1,141 | 2,973 | 152 | 5.1% | 12,134 | 2,676 | 22.1% | 1,923 (72%) | 753 |

"Value receiver" is repr_split.rb's value recv: the sample read out of a mixed Array, through `k == 0 ? v : nil`, or
through an RBS `T?` identity. Cases on nil or a value of another class are left out, as on Array. The percentage in
"Representation-caused" is of the value receiver's wrong cases. No case of the 21 families was right when run alone
(Array had nine, random draws).

## The representation-caused differences

| What Spinel does on the value receiver | Cases |
|---|---|
| raises, as CRuby does, but another class or message | 1,520 |
| raises where CRuby does not | 329 |
| does not raise where CRuby does | 38 |
| C that does not build (`'break' statement not in loop or switch statement`, a label defined twice) | 19 |
| another value or log | 17 |

| Call shape (against the op's own row) | Cases |
|---|---|
| one argument too many or too few | 831 |
| that, and the block added or dropped | 665 |
| the block added or dropped | 389 |
| the op's own count and block | 38 |

By kind: NoMethodError instead of ArgumentError 1,366, NoMethodError where CRuby answers 304 (285 of them with the block
added or dropped, as Array's `pop { }`), NoMethodError instead of TypeError 112. The 38 cases in the op's own shape
are in 19 ops: Hash's `to_proc`, `default=` and `default_proc=`, String's `strip`, `lstrip`, `rstrip`, `squeeze`,
`delete` and `count` given an argument of the wrong class (NoMethodError instead of TypeError, or another TypeError
message), File's `lineno=`, `advise` and `flush`, MatchData's `names` and `named_captures`, Method's
`original_name` and `box`, Queue's `pop` and `shift`, and Enumerator's `each`.

Array's representation-caused cases were mostly a block on a method that takes none (118 of 145) and few a wrong
count (5). The other families are the other way round: a boxed Time, Rational, Complex, Regexp or Queue answers
NoMethodError for a call with an argument count its boxed dispatch does not list, where the typed call raises
ArgumentError as CRuby does.

## Reading

- Called in the shape a program means (the op's own argument count and block), the boxed receivers answer as the
  typed ones do: 38 representation-caused cases in that shape over 1,141 ops, most of them a wrong error class.
- Where they differ is the boxed dispatch's idea of which shapes exist. A call it does not list becomes NoMethodError,
  whatever CRuby would raise or answer. One rule there (a name the owner has, called with a count its row does not
  take, raises ArgumentError) would be expected to cover most of the 1,366. The blocks need the names that the Array
  run and `results/2026-12-12-boxed-call-shapes` list.
- Without those, a boxed receiver goes wrong about as often as a typed one (6.2% against 5.1%), so the data still give
  no reason to make the boxed path the reference implementation of every builtin. They give one to make it agree with
  the typed rows on which call shapes exist and what each one raises.

## Limits

- Pairwise covering: a case changes several factors at once. The twins settle each case, not each op.
- A wrong argument count is a bug in the calling program; the 1,366 change what a `rescue ArgumentError` sees, not
  a correct program's answer. They are counted because CRuby's answer is the oracle, as in the probe itself.
- One build and one platform. The probe's own description says about four cases in ten differ across all ops on
  master, nil and other-class receivers included; these rates leave those out.
