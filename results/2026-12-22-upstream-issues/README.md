# What was filed on matz/spinel (2026-12-22)

Every issue and pull request by Yuhi-Sato on [matz/spinel](https://github.com/matz/spinel), fetched from GitHub's
search API on 2026-12-22 at about 09:26 JST. `issues.tsv` and `prs.tsv` have one line each.

| | Total | Open | Closed |
|---|---:|---:|---|
| Issues (#9933 to #17424) | 1,062 | 58 | 1,004 (1,000 completed, 4 not planned) |
| of these, naming EMI | 564 | 50 | 514 |
| Pull requests | 62 | 10 | 52 (47 merged, 5 not merged) |

"Naming EMI" (`names_emi` in `issues.tsv`) means that the title or body mentions EMI, this repository or one of its
mutators. It is a text match, not a record of how each bug was found:

- A few of the 564 failed without any mutation, while seeds were being prepared for EMI (for example
  [#13050](https://github.com/matz/spinel/issues/13050)).
- The other 498 name another source (generated programs, `--emit-rbs` round trips, the bundled packages' APIs) or
  none. Some of those came from EMI too: #12768 and #12798 did, and 137 of the 498 have code under a guard that never
  runs, such as `ARGV.size > 99`.

"Completed" is the state on GitHub; the fixes were not checked again here.

## By kind of bug

Yuhi-Sato's classification of the same 1,062 issues, from a snapshot taken at about 08:40 JST, when 59 were open. It was
made by reading the start of each issue and the commits, without building Spinel, and some issues fit two kinds.

| Kind | Issues | Open |
|---|---:|---:|
| A built-in called on or with a boxed value | 276 | 12 |
| Where a declaration takes effect (under a condition, reopened, reordered) | 219 | 14 |
| Boundaries between C types (mostly C that does not compile) | 155 | 7 |
| An unrelated class changes how a call is compiled | 85 | 3 |
| Reflection by name (`send`, `method`, `respond_to?`, ...) | 78 | 5 |
| GC roots and crashes | 38 | 13 |
| Evaluation order, an assignment used as a value | 38 | 1 |
| Error messages | 11 | 0 |
| Other | 162 | 4 |
| **Total** | **1,062** | **59** |

## Since the last results (2026-12-18)

- 2026-12-19 to 12-21: 365 issues filed. The last 62 (#17363 to #17424) are from the nightly run of 2026-12-21; each
  was reproduced on master `076e0ed7eb` before filing.
- Some candidates of [`2026-12-18-valuse-split`](../2026-12-18-valuse-split/README.md) became pull requests
  (#16521 to #16533).
- 9 pull requests were opened on 2026-12-21: 3 are merged (#17346, #17360, #17478) and 6 are open (#17209, #17271,
  #17326, #17332, #17341, #17516).

The nightly run's own output (`out/nightly/`) is not kept in this repository.
