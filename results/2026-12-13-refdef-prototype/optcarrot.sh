#!/bin/bash
# optcarrot: generated C lines, and instructions retired (3 runs) per build
T=~/spinel-bughunt/spinel-exp2
REF=$T/build/costref/fae7d552e7f383c7c5b085f19a2397e24220f437
X=${X:-$PWD/exp2}
O=$X/optc; mkdir -p $O
export TMPDIR=${TMPDIR:-/tmp}
cd $T
for m in master none boxed all; do
  if [ $m = master ]; then SP=$REF/bin/spinel; RT=$REF/lib/libspinel_rt.a; unset SPINEL_REFDEF
  else SP=$T/bin/spinel; RT=$T/lib/libspinel_rt.a; if [ $m = none ]; then unset SPINEL_REFDEF; else export SPINEL_REFDEF=$m; fi; fi
  s=$(date +%s)
  $SP --int-overflow=wrap build/optcarrot-single.rb -c --no-line-map -o $O/$m.c > $O/$m.spinel.log 2>&1 || { echo "$m: spinel failed"; tail -3 $O/$m.spinel.log; continue; }
  st=$(( $(date +%s)-s ))
  cc -O2 -Wno-all -Wno-unknown-warning-option -Wno-alloc-size-larger-than -Wno-format-truncation -ffp-contract=off -DSP_INT_OVERFLOW_MODE_WRAP -I$( [ $m = master ] && echo $REF || echo $T )/lib $O/$m.c $RT -lm -Wl,-dead_strip -o $O/$m.bin 2> $O/$m.cc.log || { echo "$m: cc failed"; tail -3 $O/$m.cc.log; continue; }
  ins=""
  for i in 1 2 3; do
    /usr/bin/time -l $O/$m.bin > $O/$m.out 2> $O/$m.time
    ins="$ins $(awk '/instructions retired/{print $1}' $O/$m.time)"
  done
  ck=$(grep -c '^checksum: 59662$' $O/$m.out)
  echo "$m spinel=${st}s c_lines=$(wc -l < $O/$m.c) checksum_ok=$ck insns:$ins"
done
