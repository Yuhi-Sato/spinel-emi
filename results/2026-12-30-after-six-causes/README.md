# After the six causes (2026-12-30)

[Upstream asked](https://github.com/matz/spinel/issues/19297#issuecomment-8135799624) to run the tester again once the six causes were mended on master.

- The 1,799 programs of the 1,696 issues filed before, on `a84540748d`: 1,760 answer as CRuby 4.0.10 does.
- All 21 mutators, `--limit 60 --mutants 3`, on `a84540748d`: 45 cases differ. After reduction, 24 causes, all still there on `b03714d459`.

`issues/` holds the text of each issue (`titles.tsv`: number and title), `reply.md` the answer to upstream.
