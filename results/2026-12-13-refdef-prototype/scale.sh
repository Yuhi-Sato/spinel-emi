#!/bin/bash
# make scale-test with master's tree and the prototype in each mode
T=~/spinel-bughunt/spinel-exp2
REF=$T/build/costref/fae7d552e7f383c7c5b085f19a2397e24220f437
X=${X:-$PWD/exp2}
mkdir -p $X/scale
for m in master none boxed all; do
  s=$(date +%s)
  if [ $m = master ]; then unset SPINEL_REFDEF; make -C $REF scale-test > $X/scale/$m.log 2>&1; rc=$?
  else if [ $m = none ]; then unset SPINEL_REFDEF; else export SPINEL_REFDEF=$m; fi; make -C $T scale-test > $X/scale/$m.log 2>&1; rc=$?; fi
  echo "$m rc=$rc $(( $(date +%s)-s ))s $(tail -1 $X/scale/$m.log)"
done
