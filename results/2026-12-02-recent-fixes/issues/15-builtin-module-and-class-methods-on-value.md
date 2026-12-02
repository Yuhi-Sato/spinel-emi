Title: Methods of a builtin module or class held in a value raise: `Math` functions, `const_get` of `IO` / `File` constants, `Process.const_defined?` / `pid`, `Dir.glob`, `Data.define`, `class_eval`, `singleton_methods`

Each program on its own; CRuby 4.0.10 prints the first column, Spinel (`13ec4862e`) the second.

| Program | CRuby | Spinel |
|---|---|---|
| `p [Math, 1][0].sqrt(4.0)` | `2.0` | `undefined method 'sqrt' for module Math (NoMethodError)` |
| `p [Math, 1][0].lgamma(1.0)` | `[0.0, 1]` | `undefined method 'lgamma' for module Math (NoMethodError)` |
| `p [IO, 1][0].const_get(:SEEK_SET)` | `0` | `uninitialized constant SEEK_SET (NameError)` |
| `p [File, 1][0].const_get(:RDONLY) == File::RDONLY` | `true` | `uninitialized constant RDONLY (NameError)` |
| `p [Process, 1][0].const_defined?(:WNOHANG)` | `true` | `undefined method 'const_defined?' for module Process (NoMethodError)` |
| `class C; end; p [C, 1][0].class_eval { 42 }` | `42` | `undefined method 'class_eval' for class C (NoMethodError)` |
| `p [Dir, 1][0].glob("/nonexistent*")` | `[]` | `undefined method 'glob' for class Dir (NoMethodError)` |
| `p [Process, 1][0].pid.is_a?(Integer)` | `true` | `undefined method 'pid' for module Process (NoMethodError)` |
| `class C; def self.s = 1; end; p [C, 1][0].singleton_methods` | `[:s]` | `undefined method 'singleton_methods' for class C (NoMethodError)` |
| `module M; end; p [M, 1][0].singleton_class?` | `false` | `undefined method 'singleton_class?' for module M (NoMethodError)` |
| `p [Data, 1][0].define(:a).new(a: 1).a` | `1` | `undefined method 'define' for class Data (NoMethodError)` |

Through other paths: `def id(v) = v; p id(IO).const_get(:SEEK_SET)` raises the same NameError,
`p id(Process).const_defined?(:WNOHANG)` answers `false`, `k = C; k = nil if ARGV.size > 99; p k.class_eval { 42 }`
raises the same NoMethodError, and `p id(Math).sqrt(4.0)` is refused at compile time ("no class in the program
defines a class method 'sqrt'"); `m = Math; m = nil if ARGV.size > 99; p m.sqrt(4.0)` is right. Written on the constant (`Math.sqrt(4.0)`, `IO.const_get(:SEEK_SET)`, `C.class_eval { 42 }`) each is right. docs/limitations.md says `::CONST` and `const_get` on a class value work.

Found by EMI: reading a value out of `[v, other][0]` does not change what the program does.

Related: #13049 (`Array[...]` / `Hash[...]` through a Class value) and #12967 (a program class method on a Class value); this is other builtin modules and methods.
