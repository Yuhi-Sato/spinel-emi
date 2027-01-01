# Can bugs of one cause be found automatically? (2027-01-01)

A trial of `tools/fingerprint.rb` and `tools/group.rb` on bugs already fixed, where the fix commit tells the cause.

**Result:** not as groups, but as a short list. For 70 of the 77 issues that have a partner, a partner is among the five
nearest of the other 104 (8 by chance). Groups made with no check put different causes together and split one cause.

## The bugs

Of the 1,720 issues, 1,360 are named by a `Fixes` line of a commit, nearly always one issue per commit: 32 commits
closed more than one. Taken: the issues of those 32 (ten of the 35 of `5cafa5912`, drawn at random), and 30 issues
closed alone, drawn at random from those filed since 2026-12-16. That is 113 issues; the three of `85d16a03c` are about
`--emit-rbs`, not about a run, and were left out.

Each of the 110 programs was run with the Spinel just before and just after its commit. 105 fail before and answer as
CRuby 4.0.10 after: `truth.tsv`, 58 causes, 94 pairs of one cause. Left out:

- #16571: refused after the fix, as intended, so there is no right answer to compare.
- #16711, #18129: right already just before the commit.
- #17411, #17415: crash under GC stress before and after. Their commit only adds a test.

Every program still failing before a commit was also run after it. Only two commits mended a program of another:
`5cafa5912` also #18914, and `08d5c75f8` also #16711.

## The nearest

Issues with a partner (a bug the same commit mended) at the top of the list, or in the first five:

| Marks | nearest (of 77) | in five (of 77) | in five, one Spinel for all (of 71) |
|---|---|---|---|
| at random | 2 | 8 | 8 |
| error | 14 | 27 | 24 |
| code (the C) | 16 | 30 | 22 |
| sense | 17 | 39 | 39 |
| cure | 20 | 45 | 30 |
| shape | 30 | 53 | 48 |
| error + code + shape, the first plan | 31 | 57 | 48 |
| **error + cure + sense + shape, the default** | **39** | **70** | **60** |
| all five | 35 | 67 | 56 |

Without the cause of ten, the default finds 60 of 67, and 50 of 61 with one Spinel.

The lines of Spinel's own source that run for the bug and not for its nearest cured form (gcov) were tried too: alone,
36 of 71 in five, and 57 instead of 60 together with the default. They need an instrumented build, so they are not in the tool.

## The ledger

`ledger/known.jsonl` holds 1,582 of the 1,720 issues, each with the fingerprint from a Spinel that still had the bug. The
others answered right in every build tried (most were mended before the oldest, of 2026-11-30) or have no program.
Among so many the partner is harder to find (`ledger_score.rb`):

| Candidates | issues | nearest | in five | in ten |
|---|---|---|---|---|
| the whole ledger | 105 | 31 | 53 | 69 |
| the issues open when the bug was filed (213 in the middle case) | 74 | 26 | 54 | 65 |

So `tools/ledger.rb near` lists the open issues apart, before the closed ones, and the new bugs of the run apart from both.

On the bugs of 2026-12-30 (23 of the 24 issues, as new, against the rest), reading the lists gave one pair to file
together, #20896 and #20897 (`Method#call` on a Proc and on a builtin class), which upstream did mend with one commit.
That commit was known to the reader, so this shows that the lists put the pair in view, not that it would be judged right.
Five more sat beside closed issues of the same construct: #20888, #20890, #20895, #20898 and #20900.

## The groups

With the default marks and the cut that scores best on these very issues, 19 pairs are rightly together, 104 pairs are
together though two commits mended them, and 75 of one commit are apart.

- Wrongly together: the same way of boxing a value (`x = nil if ARGV.size > 99`) in front of different bugs.
- Wrongly apart: one cause written in ways that share nothing, as `y(File) { |v| v }.delete` and
  `[Array, Hash, Regexp].map { |k| k.try_convert(x) { } }` (`d60429497`).

## Limits

- The marks, their weights and the rule for a missing set were chosen on these same issues. Expect less on new ones.
- A commit is a narrow cause. Two commits may mend two places of one design fault, which counts here as two causes.
- 22 issues have no cure: no single edit makes Spinel right and keeps CRuby's output.

## Again

```sh
ruby results/2027-01-01-cause-groups/score.rb
ruby results/2027-01-01-cause-groups/score.rb results/2027-01-01-cause-groups/one-version.jsonl
ruby results/2027-01-01-cause-groups/ledger_score.rb
ruby tools/group.rb --near 5 results/2027-01-01-cause-groups/fingerprints.jsonl
```
