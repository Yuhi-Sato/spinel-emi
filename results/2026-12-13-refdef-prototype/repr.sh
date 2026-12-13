#!/bin/bash
T=~/spinel-bughunt/spinel-exp2
REF=$T/build/costref/fae7d552e7f383c7c5b085f19a2397e24220f437
X=${X:-$PWD/exp2}
export TMPDIR=${TMPDIR:-/tmp}
cd $T
progs=(); while IFS= read -r l; do progs+=("$l"); done < $X/boxed-differ.txt
SPINEL_REFDEF=boxed REPR_DIFF_JOBS=6 tools/repr_diff.sh $REF/bin/spinel $T/bin/spinel "${progs[@]}" > $X/repr-boxed.txt 2>&1
echo "boxed rc=$?"
