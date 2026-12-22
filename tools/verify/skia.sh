#!/bin/bash
# skia.sh — skia--google family verification suite (run after the umbrella is
# installed in $STORE; source /home/user/work/env.sh first).
# Cases:
#   S1  nmcheck: symbols/duplicates/cycles/edge-escapes over the family
#   S2  pclink skia-md5 static standalone link + MD5("abc") RFC KAT
#   S3  pclink skia-base-base64 static standalone link + base64 KAT
#   S4  pclink skia (libskia aggregate) static + shared, public-API KAT
#   S5  negative: TU linked against raw -lskia_md5 WITHOUT its .pc closure -> must fail
#   S6  upstream parity: same KAT TU built against upstream headers + unsplit
#       one-shot lib -> byte-identical runtime output vs staged store build
#   S7  shared atom variant: libskia_md5.so from the static archive, dlopen-style link + run
set -u
STORE=${STORE:-/home/user/work/s_skia}
AN=/home/user/work/an
FAMDIR=/home/user/gcpkg/ports/skia--google
pass=0; fail=0
ok()  { echo "  PASS $1"; pass=$((pass+1)); }
bad() { echo "  FAIL $1"; fail=$((fail+1)); }

echo "S1 nmcheck"
out=$(python3 $AN/nmcheck.py "$STORE" "$FAMDIR" | head -1)
echo "  $out"
case "$out" in
  *"duplicates 0, cycles [], atoms with differing edges 0"*) ok S1 ;;
  *) bad S1 ;;
esac

MD5P=$(ls -d "$STORE"/pkg/ports__skia--google__md5-*/include/skia | head -1)
B64P=$(ls -d "$STORE"/pkg/ports__skia--google__base-base64-*/include/skia | head -1)
MD5L=$(ls -d "$STORE"/pkg/ports__skia--google__md5-*/lib | head -1)
GXX=$(ls "$STORE"/pkg/ports__gcc--gnu*/bin/g++ | head -1)
PCPATH=$(ls -d "$STORE"/pkg/*/lib/pkgconfig | tr '\n' ':')/home/user/work/deps/lib/pkgconfig

cat > /tmp/tu_b64.cpp <<EOF
#include "src/base/SkBase64.h"
#include <cstdio>
int main() {
    char dst[64];
    size_t n = SkBase64::Encode("abc", 3, dst, nullptr);
    printf("%.*s\n", (int)n, dst);
    return 0;
}
EOF

echo "S2 pclink skia-md5 static + RFC KAT"
GOT=$(bash $AN/pclink.sh "$STORE" skia-md5 static /tmp/tu_md5.cpp "900150983CD24FB0D6963F7D28E17F72")
[ $? -eq 0 ] && ok S2 || { echo "$GOT"; bad S2; }

echo "S3 pclink skia-base-base64 static + KAT"
GOT=$(bash $AN/pclink.sh "$STORE" skia-base-base64 static /tmp/tu_b64.cpp "YWJj")
[ $? -eq 0 ] && ok S3 || { echo "$GOT"; bad S3; }

echo "S4 pclink skia aggregate static+shared (public API KAT)"
cat > /tmp/tu_pub.cpp <<'EOF'
#include "include/core/SkPoint.h"
#include <cstdio>
int main() {
    float len = SkPoint::Length(3.0f, 4.0f);
    printf("%.1f\n", (double)len);
    return 0;
}
EOF
bash $AN/pclink.sh "$STORE" skia static /tmp/tu_pub.cpp "5.0" && ok S4a || bad S4a
bash $AN/pclink.sh "$STORE" skia shared /tmp/tu_pub.cpp "5.0" && ok S4b || bad S4b

echo "S5 negative: raw -lskia_md5 without .pc closure must fail to link"
INCC=$(ls -d "$STORE"/pkg/ports__skia--google__config-*/include/skia | head -1)
INCI=$(ls -d "$STORE"/pkg/ports__skia--google__config-*/share/skia-internal | head -1)
if "$GXX" -O1 -I"$MD5P" -I"$INCC" -I"$INCI" /tmp/tu_md5.cpp -o /tmp/t_neg -L"$MD5L" -lskia_md5 2>/tmp/neg.err; then
  bad S5
else
  grep -q "undefined reference" /tmp/neg.err && ok S5 || { echo "  wrong failure mode:"; head -2 /tmp/neg.err; bad S5; }
fi

echo "S6 upstream-parity: unsplit one-shot build vs staged atom build"
UB=/home/user/work/ub/skia
if [ -f "$UB/libskia_unsplit.a" ]; then
  INC=$(ls -d "$STORE"/pkg/ports__skia--google__config-*/include/skia | head -1)
  INCI=$(ls -d "$STORE"/pkg/ports__skia--google__config-*/share/skia-internal | head -1)
  "$GXX" -O1 -I"$UB" -I"$INC" -I"$INCI" /tmp/tu_md5.cpp -o /tmp/t_ub "$UB/libskia_unsplit.a" -L/usr/lib/x86_64-linux-gnu 2>/tmp/ub.err \
    && [ "$(/tmp/t_ub)" = "900150983CD24FB0D6963F7D28E17F72" ] && ok S6 || { echo "  unsplit run mismatch"; head -2 /tmp/ub.err; bad S6; }
else
  echo "  SKIP (unsplit lib not built yet)"
fi

echo "S7 shared atom variant: .so from static archive"
CLOSURE=$(PKG_CONFIG_PATH="$PCPATH" pkg-config --static --libs-only-other --libs-only-l --libs-only-L skia-md5)
if "$GXX" -shared -o /tmp/libskia_md5.so -Wl,--whole-archive "$MD5L"/libskia_md5.a -Wl,--no-whole-archive $CLOSURE -L/usr/lib/x86_64-linux-gnu 2>/tmp/so.err; then
  "$GXX" -O1 -I"$MD5P" -I"$INCC" -I"$INCI" /tmp/tu_md5.cpp -o /tmp/t_so /tmp/libskia_md5.so -Wl,-rpath,/tmp 2>/tmp/so2.err \
    && [ "$(/tmp/t_so)" = "900150983CD24FB0D6963F7D28E17F72" ] && ok S7 || { echo "  so link/run fail"; head -2 /tmp/so2.err; bad S7; }
else
  echo "  so build fail"; head -2 /tmp/so.err; bad S7
fi

echo "== skia.sh: $pass PASS / $fail FAIL"
[ $fail -eq 0 ]
