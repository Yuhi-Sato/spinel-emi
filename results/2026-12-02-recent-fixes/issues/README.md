# Issue drafts for matz/spinel

Drafts 01-07 were filed as #13450-#13456; `filed-by-user.tsv` lists the issues filed from this account, to check new drafts against. Written from `../reduced/`, each rechecked by hand on Spinel `13ec4862e` (master on 2026-12-02) and CRuby 4.0.10, and
searched for among matz/spinel's issues (open and closed) by keyword. Not filed: this session cannot write to
matz/spinel. Each file's first line is the title.

| File | What | Related |
|---|---|---|
| `01-gc-format-array-argument.md` | GC stress: `(x; "%d") % [42]` loses the converted Array argument (`too few arguments`) | filed as #13450; same mechanism as #13390 |
| `02-yielder-yield-boxed.md` | `Yielder#yield` on a yielder read from `[y, 1][0]` or `(nil; y)`: NoMethodError | filed as #13451 |
| `03-class-value-new-builtin.md` | `new` on `Random` / `BasicObject` / `Thread::SizedQueue` held in a Class value: NoMethodError | filed as #13452 |
| `04-class-value-name-with-singleton-name.md` | `name` on a nilable Class value, when another class defines `self.name`: NoMethodError | filed as #13453 |
| `05-reopened-integer-method-boxed-bignum.md` | a reopened `Integer#bit_length` is skipped for a Bignum read from an Array or a Hash | filed as #13454 |
| `06-catch-throw-sum-build.md` | `catch(:z) { 1 + (nil; throw(:z, 3)) }`: C does not build | filed as #13455 |
| `07-lazy-with-index-nilable-build.md` | `map` on a nilable `lazy.with_index` of Strings: C does not build | filed as #13456 |
| `08-comment-on-12994.md` | a comment for #12994: `String#<<` Method through a parameter | #12994 |
| `09-kernel-module-function-boxed-kernel.md` | `public_send(:Array, nil)` / `send(:Array, nil)` on a nilable `Kernel` value: "private method" / `nil` | |
| `10-send-private-kernel-method-boxed-integer.md` | `[5, :x][0].send(:Integer, "18")`: "private method 'Integer' called" | |
| `11-method-defined-kernel-nilable.md` | `Kernel.private_method_defined?(n)` with a nilable name, `method_defined?` on a nilable `Kernel`: false | |
| `12-struct-new-member-from-value.md` | `Struct.new([:x, 1][0], :y)`: "struct size differs"; with `keyword_init:` "unknown keywords" | near closed #11342 |
| `13-struct-constant-from-array-loses-name.md` | `Pair = [Struct.new(:a, :b), nil][0]`: inspect without the name | near closed #12993 |
| `14-method-missing-super-args-lost.md` | `super([n, 1][0], 1)` in `method_missing`: `e.args` is `[]` | |
| `15-builtin-module-and-class-methods-on-value.md` | `Math` functions, `IO` / `File` `const_get`, `Process.const_defined?`, `class_eval` on a module or class held in a value | |
| `16-enumerator-feed-nilable.md` | `feed` on a nilable Enumerator: NoMethodError | |
| `17-initialize-clone-class-value.md` | `[Doc, 1][0].new.clone` skips `initialize_clone` | near closed #13158 |
| `18-map-range-from-array-nil-answer.md` | `[(0..2), 1][0].map { nil-or-Integer }`: TypeError | |

`08-comment-on-12994.md` also has `[%i(a b), 1][0].each(&method(:attr_accessor))`.
