# Which call shapes a boxed receiver takes, against a typed one (2026-12-12, Spinel 38b0260be)

The question: Spinel decides which argument counts and blocks a builtin takes in two places, the typed builtin rows
(`src/builtin_ops.c`) and, for a boxed receiver, the boxed face table (`PolyFace` in `src/types.c`) with several
lists of names beside it. Where do the two disagree? Spinel master `38b0260be`, macOS arm64, Apple clang 21.0.0,
CRuby 4.0.10.

```sh
# in the Spinel tree: every shape (argument count x block) of each op once, on a typed and on a boxed receiver,
# every other factor pinned (14 min at --jobs 6; confirmation on)
for r in typed boxed; do
  ruby tools/builtin_row_probe.rb --ops '^(Array|Hash|String|Range|Range\(String\)|Range\(Float\))#' \
    --only "recv=$r,sample=s0,a0=typed,a1=typed,a2=typed,wval=str,wrap=none,mode=default" \
    --no-reduce --jobs 6 --out "$S/$r"
done
ruby pair.rb SPINEL "$S"            # writes $S/diffs.tsv and prints the table below
ruby classes.rb "$S"                # the boxed-only differences by kind
ruby face_vs_rows.rb SPINEL         # the static comparison
```

`diffs.tsv` has one line per shape where the two receivers do not both agree with CRuby.

## Result

715 ops, 3,640 shapes on each receiver. The typed receiver answered 234 wrong and refused 109; the boxed one answered
592 wrong (16.3%) and refused 4.

| Both agree with CRuby | Boxed only wrong | Typed only wrong | Both wrong, alike | Both wrong, differently |
|---|---|---|---|---|
| 2,906 | 396 | 142 | 150 | 47 |

89 of the 142 typed-only shapes are the typed lowering refusing the probe's `{ |*b| ... }` block. The 396 boxed-only
shapes span 184 methods:

| What the boxed receiver does | Methods | Shapes |
|---|---|---|
| NoMethodError when a block is added to a call CRuby answers | 49 | 127 |
| NoMethodError when the block is dropped (CRuby answers an Enumerator) | 18 | 19 |
| NoMethodError instead of ArgumentError or TypeError for a wrong argument count or class | 87 | 198 |
| no ArgumentError for a wrong argument count | 8 | 12 |
| C that does not build (`'break' statement not in loop or switch statement`, a label defined twice) | 4 | 9 |
| another value or log | 18 | 31 |

- The added block: Array 19 methods, Hash 5, String 25. fe677af4f (a boxed receiver drops a block given to `pop`,
  `shift`, `rotate!` and 12 other names; not merged yet) covers 14 of Array's; it leaves `union`, `difference`,
  `intersection`, `fetch_values` and `shuffle`, Hash's `to_hash`, `to_proc` and `zip`, and 22 of String's (`upcase`,
  `strip`, `tr`, `hex`, ...). String's `gsub`, `sub` and `match` use the block, so a list of names whose block is
  dropped cannot cover them.
- The dropped block: `collect!`, `map!`, `select!`, `reject!`, `delete_if`, `keep_if`, `sort_by!` and others on
  Array and Hash.
- The wrong count: mostly Range(String) (32 methods) and Range(Float) (27), down to `==` and `begin`.

The static comparison of the two tables finds 115 of the 153 (owner, name) pairs present in both taking different
shapes. That overstates the disagreement: the boxed path also decides by the lists of names, which the table does not
show. The run above is the count.

## Limits

- One case per shape, with typed arguments and one sample: a shape that goes wrong only with another argument or
  sample is not counted.
- Six families. `results/2026-12-12-builtin-row-repr-all` runs the probe's full covering array on every family
  but Array (Array's is in `results/2026-12-11-array-builtin-row-repr`).
