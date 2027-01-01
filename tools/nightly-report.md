# Nightly EMI run: what the scheduled task does

Run from `~/spinel-emi` every night at 20:00 (local). Upstream Spinel is checked out and built at `~/spinel`.

## 0. One run a day

If `out/nightly/<DATE>/nightly.log` already exists (today's run was started early by hand, or is still running), do
not start another: say so in one line and stop.

`<DATE>` is the night's date: a run started before noon (the Mac was asleep or the app closed at 20:00) belongs to the
night before. `nightly.rb` prints the directory it uses as `night <DATE>: <directory>`; take `<DATE>` from there. It
starts nothing, and says why, when that night's `nightly.log` exists, `~/spinel` is not on `master`, or tracked files
there are changed. When 23:00 has passed or is more than 8 hours away, it runs for 3 hours from its start instead.

## 1. Fuzz (20:00 - 23:00)

`nightly.rb` pulls and builds whatever branch `~/spinel` is on, so first make sure it is on `master` with no tracked
changes (`git -C ~/spinel switch master` if a PR branch was left checked out; if tracked files are modified, stop and
say so in the report).

```sh
cd ~/spinel-emi && RBENV_VERSION=4.0.10 ruby tools/nightly.rb --until 23:00
```

Run it in the background and wait for it to finish (3 to 4 hours; it also reduces up to 60 cases at the end, 20 to 50 minutes). It
writes `out/nightly/<DATE>/`: `nightly.log`, `spinel-sha.txt`, one directory per mutator, `triage.txt`, and
`reduced.txt` (the case directories whose `min.rb` was written) and `causes.txt` and `near.md` (see step 2).

Type-widening bugs (a value that may hold more than one type, Spinel's boxed path) are reported like any other since
2026-12-22: `widen.rb` is one of the mutators, and no case is set aside in a `widen_<tier>/`.

`nightly.rb` removes its own temporary files, and what earlier runs left. For the compiles you do by hand from here on,
make one directory with `mktemp -d`, run every `spinel` and `make` with `TMPDIR` set to it, and remove it (only it) when
the night ends: a killed compiler leaves hundreds of MB, and the task does not start when the disk is short of space.

## 2. Check each reduced case

For each directory in `reduced.txt` (`<mutator>/<tier>/<seed>-<n>`):

1. Run `min.rb` with `RBENV_VERSION=4.0.10 ruby --enable-frozen-string-literal min.rb` and build/run it with
   `~/spinel/spinel min.rb -o /tmp-dir/m && /tmp-dir/m` (use a scratch directory, not a fixed /tmp path). Keep it only
   if CRuby runs cleanly (no warning, exit 0) and Spinel still differs (wrong output, C build error, crash or hang).
2. A `widened to untyped` warning from `~/spinel/spinel --warn-widen min.rb -o ...` is no reason to hold a case back.
   When there is one, say in the issue or PR which value has to be able to hold another type.
3. Shrink it further by hand if a few more lines obviously go (keep checking step 1). Remove EMI leftovers that do not
   matter (`emi_u`, `ARGV.size > 99` guards) when the bug stays.
4. `stress_wrong` / `stress_crash` cases (GC stress, not reduced by the script): check by hand that `mutant.rb`
   still fails under `SPINEL_GC_STRESS=2 SPINEL_GC_VERIFY=1` and answers right without it, shrink it by hand, and
   treat it like the others; the issue says it needs those variables.
5. Hold back the refusals of forms upstream knows it does not support
   ([comment of 2026-12-28](https://github.com/matz/spinel/issues/19297#issuecomment-8135799624)): `send` of a name known
   only at run time on `Math` or `File`; `parameters` of a builtin's Method object, and `Kernel.method(:format)`;
   `undef_method` in a block; `define_method` on a value of any class, and `alias_method` with a name known only at run
   time; a builtin module mixed in, or a `def` of a name another method answers, under a condition only the run decides.
   A refusal at compile time or a `NotImplementedError` in one of these is not filed. A silent wrong answer or C that
   does not compile is, also in these forms. `causes.txt` marks each case `hold` or `file` (`ruby tools/cause.rb DIR`
   after shrinking by hand). It reads the program and what Spinel printed, not the reason of the bug: look at a `hold`
   case whose refusal names something else. List what was held in `out/nightly/<DATE>/held.tsv` (case directory, form
   numbers, one line on the refusal).
6. Group cases that share a cause: they go into one issue, the smallest program first and the others below it. Silent
   wrong answers and compiler crashes come first. `near.md` has for each case the three other cases of the night and the
   five known bugs most like it, with the marks they share. Read the programs side by side and decide for each pair:
   - **one cause:** the same value, call or declaration goes wrong in the same way, and the rest of the two programs only
     brings it about. Sharing the way a value gets boxed (`x = nil if ARGV.size > 99`, `y(v) { |v| v }`) or the text of
     the error is not enough: most pairs that looked alike only for that had two causes.
   - **not sure:** try the edit that cures one (its `cures` in `fingerprints.jsonl`) on the other. If it is still not
     clear, treat them as two causes and say in the report that they may be one. Never drop a case for being near.
   - **two causes:** go on.

   The likeness is a hint for the order of reading and has no value from which two bugs are one. Nor does the list
   prove that a cause is new: on past issues the five open ones held the partner for 54 of 74, and the five of the whole
   ledger for 53 of 105. So do step 3 all the same.

   When a case is of one cause with a known bug:
   - the known issue is open: do not file it; list it in the report as `same cause as #N`.
   - the known issue is closed and its fix is in the `master` under test: the fix did not reach this case. File it, with
     `Related to #N, which is fixed.` in the body.

   Write the decisions to `out/nightly/<DATE>/same.tsv`: case directory, `same` / `unsure` / `new`, the other case or
   issue, one line on why. After shrinking a case by hand, make the list again for it:

   ```sh
   RBENV_VERSION=4.0.10 ruby tools/fingerprint.rb --spinel ~/spinel/spinel DIR... > out/nightly/<DATE>/fingerprints.jsonl
   RBENV_VERSION=4.0.10 ruby tools/ledger.rb near --ledger ledger/known.jsonl --ledger out/nightly/ledger.jsonl \
     --repo ~/spinel out/nightly/<DATE>/fingerprints.jsonl > out/nightly/<DATE>/near.md
   ```

   Cases that need GC stress take `--stress` in the first command, in a run of their own.

## 3. Deduplicate against upstream

For each remaining bug, search matz/spinel issues and PRs, open and closed:

```sh
gh issue list -R matz/spinel --state all --limit 30 --search "<key method / construct / error text>"
gh pr list -R matz/spinel --state all --limit 30 --search "<same>"
```

Also skip anything listed in `out/nightly/filed.tsv` (issues this job filed before) and anything that is fixed on
current `master` (rebuild was done at step 1, so a case that no longer reproduces is fixed). When unsure whether it is
a duplicate, do not file it: list it in the report as "possible duplicate of #N".

## 4. Issue mode or PR mode

First count every issue the logged-in account has open on matz/spinel (all of them, not only the ones this job
filed):

```sh
gh issue list -R matz/spinel --author @me --state open --limit 1000 --json number --jq length
```

Then get the night's cap on that total, once `nightly.rb` has finished and before filing anything:

```sh
RBENV_VERSION=4.0.10 ruby tools/open_cap.rb
```

It prints the cap (100 on 2026-12-22) and why it was kept or raised by 20. The user asked for it to go up while upstream
keeps up with closing the issues; the rules are at the top of the script. It decides once a night and keeps its answers
in `out/nightly/cap.tsv`: never change the cap or that file by hand. If it fails, use the cap of the file's last line.

The total of the account's open issues on matz/spinel is never to go above the cap. It is not a count of the
repository's issues, nor of one night's.

- **Fewer open than the cap:** issue mode, step 4a. Count again before each `gh issue create`, and stop filing once the
  total is at the cap: the bugs left over that night go through step 4b.
- **At the cap or above:** PR mode, step 4b. File no new issue that night, so new bugs get a fix instead.

## 4a. File issues (issue mode)

File every bug that passes the checks above, one issue per cause, as long as the account's open total stays within
the cap (step 4; there is no cap per night). Spinel's CONTRIBUTING: an issue says "I will not work on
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

<when other programs share the cause: "The same cause:", then each of them with its two outputs>

Found by EMI testing (mutator `<name>`, seed test `test/<seed>.rb`).
````

```sh
gh issue create -R matz/spinel --title "<title>" --body-file <file>
```

Append one line per filed issue to `out/nightly/filed.tsv`: date, issue URL, title, case directory. Then add it to the
ledger of this machine, once for the smallest program of the issue, so that the next night knows it:

```sh
RBENV_VERSION=4.0.10 ruby tools/ledger.rb add --to out/nightly/ledger.jsonl --issue <N> --title "<title>" \
  --fingerprints out/nightly/<DATE>/fingerprints.jsonl <case directory>
```

If `gh auth status` says it is not logged in, do not file anything: write the drafts to `out/nightly/<DATE>/issues/`
and say in the report that `gh auth login` is needed.

## 4b. Open pull requests (PR mode)

For every bug that passed steps 2 and 3, clearest and smallest first, try a fix and open one pull request per bug
(no cap per night; `make gate` takes a long time, so stop starting a new fix after 05:00 and leave the rest pending).
Follow Spinel's CONTRIBUTING.md: a PR needs
no issue, one bug per PR, keep it small.

1. Work in `~/spinel` itself. It has `origin` = matz/spinel (fetch only; its push URL is disabled) and `fork` =
   https://github.com/Yuhi-Sato/spinel.git, with `core.hooksPath tools/hooks` (`make hooks`). Before each fix, the tree
   must be clean (`git status --short` shows nothing tracked); then `git fetch origin` and `git switch -c
   emi/<seed>-<DATE> origin/master`. After each fix (PR opened or given up), `git switch master` and `make`, so the
   next fuzz run and the next fix start from upstream master.
2. Fix the cause in the layer that owns it (docs/internals/architecture.md); either the program answers as CRuby does,
   or Spinel refuses it at compile time with a `spinel: FILE:LINE: ...` message (then update docs/limitations.md).
   Add the reproducer as `test/<name>.rb` with its `.expected` from CRuby 4.0.10 `--enable-frozen-string-literal`
   (and the header markers CONTRIBUTING asks for, e.g. `# spinel: int64`).
3. Run `LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8 GATE_RUBY=$(RBENV_VERSION=4.0.10 rbenv which ruby) make gate GATE_JOBS=4 2>&1 | tee gate.log` (without a UTF-8 locale `value-edges-check` fails, and without `GATE_RUBY` the legs that compare with CRuby are skipped) and keep its summary
   (`grep -E 'Tests:|scale-test|gate:' gate.log`). Open the PR only if the gate passes. If optcarrot's C changes, add
   callgrind numbers as CONTRIBUTING says.
4. Commit (the pre-commit hook must pass; never `--no-verify`), push the branch to `fork`, and open it with
   `gh pr create -R matz/spinel --head Yuhi-Sato:<branch> --title "<what it fixes>" --body-file <file>`. Never open it
   as a draft (the user's rule): it goes up ready for review, after the gate has passed. Body: a few lines on what was wrong, the reproducer, CRuby vs Spinel output, the gate summary, and "Found by EMI testing
   (mutator `<name>`, seed test `test/<seed>.rb`)."
5. Append one line per PR to `out/nightly/prs.tsv`: date, PR URL, title, case directory, branch.

A bug that cannot be fixed cleanly that night (no clear fix, gate fails for a reason the change causes, out of time)
gets **no** PR and **no** issue: write its draft issue to `out/nightly/<DATE>/issues/`, append it to
`out/nightly/pending.tsv` (date, case directory, one-line reason), and list it in the report. A later night in issue
mode files the pending ones first (after checking they still reproduce and are not duplicates); a later night in PR
mode may try them again.

## 5. Report

Write `out/nightly/<DATE>/report.md` in Japanese: Spinel sha, totals per mutator (from each `summary.tsv`, with
`widen` as one of them), the mode of the night (issue or PR, with the open-issue count, the cap and
its reason), the
issues filed or PRs opened (links, and the gate summary of each PR), bugs held back (possible duplicates, those of one cause with an open issue, unclear, and the count per cause in `held.tsv`) with
why, and any problem with the run itself. End the session with a short Japanese summary of the same.

Outside PR mode, do not change `~/spinel` beyond `git pull` and `make`, and never commit or push in `~/spinel-emi`.
Commits and pushes happen only in PR mode, only on `emi/*` branches of `~/spinel`, and are pushed only to `fork`.
Leave `~/spinel` on `master` when the night ends. Never push to
matz/spinel and never merge. Do not post anything except the issues and pull requests above.
