#!/bin/bash
# deterministic compile work (build/spinel-work: node-table work count) per program, master vs the prototype
T=~/spinel-bughunt/spinel-exp2
REF=$T/build/costref/fae7d552e7f383c7c5b085f19a2397e24220f437
X=${X:-$PWD/exp2}
O=$X/wcount; mkdir -p $O/rows
export TMPDIR=${TMPDIR:-/tmp}
cd $T
programs=(); while IFS= read -r l; do programs+=("$l"); done < $X/wsample.txt
printf '%s\0' "${programs[@]}" | xargs -0 -P 10 -n 1 bash -c '
  REF=$1; T=$2; O=$3; p=$4
  k=$(echo "$p" | tr "/" "_")
  [ -s "$O/rows/$k.tsv" ] && exit 0
  row="$p"
  for m in master none boxed all; do
    if [ $m = master ]; then SW=$REF/build/spinel-work; unset SPINEL_REFDEF; else SW=$T/build/spinel-work; if [ $m = none ]; then unset SPINEL_REFDEF; else export SPINEL_REFDEF=$m; fi; fi
    w=$("$SW" -S --no-line-map "$p" 2>&1 >/dev/null | sed -n "s/^spinel-work: //p" | tail -1)
    row="$row	${w:--}"
  done
  echo "$row" > "$O/rows/$k.tsv"
' _ "$REF" "$T" "$O"
find $O/rows -name "*.tsv" -exec cat {} + > $O/all.tsv
echo DONE $(wc -l < $O/all.tsv)
