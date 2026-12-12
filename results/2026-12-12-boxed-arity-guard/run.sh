#!/bin/bash
# Probe every receiver family with one Spinel tree and its own binary: run.sh TREE OUT
# (tools/builtin_row_probe.rb of that tree, every op of the family, no reduction or confirmation, 6 jobs)
tree=$1; out=$2
for fam in Array Hash String Range 'Range(String)' 'Range(Float)' Symbol Integer Float Rational Complex Time \
           MatchData Regexp Enumerator Queue Mutex Exception Method Proc Random File; do
  d=$out/$(echo "$fam" | tr -d '()')
  re="^$(echo "$fam" | sed 's/(/\\(/; s/)/\\)/')#"
  mkdir -p "$d"
  echo "== $fam  $(date +%H:%M:%S)"
  (cd "$tree" && SPINEL="$tree/spinel" ruby tools/builtin_row_probe.rb --ops "$re" --no-reduce --no-confirm \
     --jobs 6 --out "$d/probe" > "$d/probe.log" 2>&1)
done
echo "ALL DONE $(date +%H:%M:%S)"
