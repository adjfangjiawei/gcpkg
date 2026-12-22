#!/bin/bash
f=$1
o=obj4/$(echo "$f" | tr '/' '_' | sed 's/\.cpp$/.o/;s/\.cc$/.o/')
extra=""
case "$f" in
  *SkOpts_ml3*) extra="-march=haswell" ;;
  *SkOpts_ml4*) extra="-march=x86-64-v4" ;;
  *TransformHsw*) extra="-mavx2 -mf16c" ;;
  *TransformSkx*) extra="-march=x86-64-v4" ;;
esac
g++ -O2 -DNDEBUG -march=x86-64 $extra -fPIC -I/home/user/work/s_skia/pkg/ports__skia--google__config-148.0.0-25f6051bc96cbcb7/include/skia -I/home/user/work/s_skia/pkg/ports__skia--google__config-148.0.0-25f6051bc96cbcb7/share/skia-internal -Iupstream -DSKIA_IMPLEMENTATION=1 -DSK_DISABLE_TRACING -std=c++20 -ffp-contract=off -Wno-attributes -Wno-deprecated-declarations -Wno-unused-parameter -c "upstream/$f" -o "$o" 2>>err4.log
