#!/bin/bash
# every gate-costs program to C with master and with the prototype unset / boxed / all.
# Master's C names packages under its own tree (build/costref/<sha>/), so that prefix is cut before comparing.
# Per program: mentions of the eight names, then for each build exit, CPU seconds, C lines,
# and lines that differ from master's C (diff -> < and > lines). For the unset build, the diff is kept.
T=~/spinel-bughunt/spinel-exp2
REF=$T/build/costref/fae7d552e7f383c7c5b085f19a2397e24220f437
X=${X:-$PWD/exp2}
O=$X/cdiff3; mkdir -p $O/rows $O/dnone $O/dboxed
export TMPDIR=${TMPDIR:-/tmp}
cd $T
shopt -s nullglob
programs=(); while IFS= read -r l; do programs+=("$l"); done < $X/redo.txt
printf '%s\0' "${programs[@]}" | xargs -0 -P 10 -n 1 bash -c '
  REF=$1; T=$2; O=$3; p=$4; ulimit -t 90
  k=$(echo "$p" | tr "/" "_")
  [ -s "$O/rows/$k.tsv" ] && exit 0
  w=$(mktemp -d "$TMPDIR/cd.XXXXXX")
  ment=$(grep -cE "\.(first|sort|min|max|reverse|include\?|join|count)\b" "$p")
  row="$p	$ment"
  for m in master none boxed all; do
    if [ $m = master ]; then SP=$REF/bin/spinel; unset SPINEL_REFDEF; else SP=$T/bin/spinel; if [ $m = none ]; then unset SPINEL_REFDEF; else export SPINEL_REFDEF=$m; fi; fi
    /usr/bin/time -p "$SP" -S --no-line-map "$p" > "$w/$m.raw" 2> "$w/$m.err"; rc=$?
    sed -e "s#${REF}/##g" -e "s#${T}/##g" "$w/$m.raw" > "$w/$m.c"
    t=$(awk "/^user/{u=\$2} /^sys/{s=\$2} END{printf \"%.2f\", u+s}" "$w/$m.err")
    l=$(wc -l < "$w/$m.c" | tr -d " ")
    d=0
    if [ $m != master ]; then
      diff "$w/master.c" "$w/$m.c" > "$w/$m.diff"
      d=$(grep -c "^[<>]" "$w/$m.diff")
      [ "$d" != 0 ] && [ $m != all ] && head -c 300000 "$w/$m.diff" > "$O/d$m/$k.diff"
    fi
    row="$row	$rc	$t	$l	$d"
  done
  echo "$row" > "$O/rows/$k.tsv"
  for f in "$w"/*; do : > "$f"; done
' _ "$REF" "$T" "$O" 2>/dev/null
find $O/rows -name "*.tsv" -exec cat {} + > $O/all.tsv
echo DONE $(wc -l < $O/all.tsv)
