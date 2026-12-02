# Issue drafts for matz/spinel

Written from `../reduced/`, each rechecked by hand on Spinel `13ec4862e` (master on 2026-12-02) and CRuby 4.0.10, and
searched for among matz/spinel's issues (open and closed) by keyword. Not filed: this session cannot write to
matz/spinel. Each file's first line is the title.

| File | What | Related |
|---|---|---|
| `01-gc-format-array-argument.md` | GC stress: `(x; "%d") % [42]` loses the converted Array argument (`too few arguments`) | #13389 (other direction) |
| `02-yielder-yield-boxed.md` | `Yielder#yield` on a yielder read from `[y, 1][0]` or `(nil; y)`: NoMethodError | |
| `03-class-value-new-builtin.md` | `new` on `Random` / `BasicObject` / `Thread::SizedQueue` held in a Class value: NoMethodError | docs say `.new` on a class value works |
| `04-class-value-name-with-singleton-name.md` | `name` on a nilable Class value, when another class defines `self.name`: NoMethodError | |
| `05-reopened-integer-method-boxed-bignum.md` | a reopened `Integer#bit_length` is skipped for a Bignum read from an Array or a Hash | |
| `06-catch-throw-sum-build.md` | `catch(:z) { 1 + (nil; throw(:z, 3)) }`: C does not build | |
| `07-lazy-with-index-nilable-build.md` | `map` on a nilable `lazy.with_index` of Strings: C does not build | |
| `08-comment-on-12994.md` | a comment for #12994: `String#<<` Method through a parameter | #12994 |
