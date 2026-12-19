# Nightly EMI run: what the scheduled task does

Run from `~/spinel-emi` every night at 20:00 (local). Upstream Spinel is checked out and built at `~/spinel`.

## 1. Fuzz (20:00 - 23:00)

```sh
cd ~/spinel-emi && RBENV_VERSION=4.0.1 ruby tools/nightly.rb --until 23:00
```

Run it in the background and wait for it to finish (about 3 hours; it also reduces up to 15 cases at the end). It
writes `out/nightly/<DATE>/`: `nightly.log`, `spinel-sha.txt`, one directory per mutator, `triage.txt`, and
`reduced.txt` (the case directories whose `min.rb` was written).

Every mutator runs with `--warn-widen yes`. A difference whose mutant makes Spinel's `--warn-widen` name a parameter
or return that the seed did not is a type-widening (boxed slow path) bug: it is in `widen_<tier>/` and is **not
reported**. Only count those.

## 2. Check each reduced case

For each directory in `reduced.txt` (`<mutator>/<tier>/<seed>-<n>`):

1. Run `min.rb` with `RBENV_VERSION=4.0.1 ruby --enable-frozen-string-literal min.rb` and build/run it with
   `~/spinel/spinel min.rb -o /tmp-dir/m && /tmp-dir/m` (use a scratch directory, not a fixed /tmp path). Keep it only
   if CRuby runs cleanly (no warning, exit 0) and Spinel still differs (wrong output, C build error, crash or hang).
2. Compile `min.rb` once more with `~/spinel/spinel --warn-widen min.rb -o ...`. If it prints any
   `widened to untyped` warning, treat it as a type-widening bug: do not report it.
3. Shrink it further by hand if a few more lines obviously go (keep checking step 1). Remove EMI leftovers that do not
   matter (`emi_u`, `ARGV.size > 99` guards) when the bug stays.
4. `stress_wrong` / `stress_crash` cases (GC stress, not reduced by the script): check by hand that `mutant.rb`
   still fails under `SPINEL_GC_STRESS=2 SPINEL_GC_VERIFY=1` and answers right without it, shrink it by hand, and
   treat it like the others; the issue says it needs those variables.
5. Group cases that are the same bug (same construct, same wrong behaviour); keep the smallest.

## 3. Deduplicate against upstream

For each remaining bug, search matz/spinel issues and PRs, open and closed:

```sh
gh issue list -R matz/spinel --state all --limit 30 --search "<key method / construct / error text>"
gh pr list -R matz/spinel --state all --limit 30 --search "<same>"
```

Also skip anything listed in `out/nightly/filed.tsv` (issues this job filed before) and anything that is fixed on
current `master` (rebuild was done at step 1, so a case that no longer reproduces is fixed). When unsure whether it is
a duplicate, do not file it: list it in the report as "possible duplicate of #N".

## 4. File issues

File at most **3** new issues per night, the clearest first. Spinel's CONTRIBUTING: an issue says "I will not work on
this"; describe the why, keep it short. Title in English, concise (what construct, what goes wrong). Body:

````markdown
<one or two sentences: what Spinel does wrong>

```ruby
<min.rb>
```

CRuby 4.0 (`--enable-frozen-string-literal`):
```
<CRuby output>
```

Spinel (<short sha>):
```
<Spinel output, or the C error / crash message>
```

Found by EMI testing (mutator `<name>`, seed test `test/<seed>.rb`).
````

```sh
gh issue create -R matz/spinel --title "<title>" --body-file <file>
```

Append one line per filed issue to `out/nightly/filed.tsv`: date, issue URL, title, case directory.

If `gh auth status` says it is not logged in, do not file anything: write the drafts to `out/nightly/<DATE>/issues/`
and say in the report that `gh auth login` is needed.

## 5. Report

Write `out/nightly/<DATE>/report.md` in Japanese: Spinel sha, totals per mutator (from each `summary.tsv`, with the
`widen_*` counts shown apart as excluded), the issues filed (links), bugs held back (possible duplicates, unclear) with
why, and any problem with the run itself. End the session with a short Japanese summary of the same.

Do not commit, push, or change `~/spinel` beyond `git pull` and `make`. Do not post anything except the issues above.
