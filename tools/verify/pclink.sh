#!/bin/bash
# pclink.sh <store> <pc-name> <static|shared> <tu.cpp> [expected-output]
# pkg-config --static standalone linking check: compile+link <tu.cpp> against the
# installed .pc closure with the store's toolchain gcc; run and compare output.
set -u
STORE=$1; PC=$2; MODE=$3; TU=$4; EXPECT=${5:-}
case "$TU" in
  *.cpp|*.cc|*.cxx) CC=$(ls "$STORE"/pkg/ports__gcc--gnu*/bin/g++ 2>/dev/null | head -1); [ -z "$CC" ] && CC=/usr/bin/g++ ;;
  *) CC=$(ls "$STORE"/pkg/ports__gcc--gnu*/bin/gcc 2>/dev/null | head -1); [ -z "$CC" ] && CC=/usr/bin/gcc ;;
esac
PCPATH=$(ls -d "$STORE"/pkg/*/lib/pkgconfig 2>/dev/null | tr '\n' ':')/home/user/work/deps/lib/pkgconfig
case "$MODE" in
  static) FLAGS="--static" ;;
  shared) FLAGS="" ;;
  *) echo "bad mode"; exit 2 ;;
esac
CFLAGS=$(PKG_CONFIG_PATH="$PCPATH" pkg-config $FLAGS --cflags "$PC") || exit 3
LIBS=$(PKG_CONFIG_PATH="$PCPATH" pkg-config $FLAGS --libs "$PC") || exit 3
OUT=$(mktemp -d)/t
# shellcheck disable=SC2086
"$CC" -O1 "$TU" -o "$OUT" $CFLAGS $LIBS -L/usr/lib/x86_64-linux-gnu 2>/tmp/pclink_err.txt
rc=$?
if [ $rc -ne 0 ]; then
  echo "pclink[$PC/$MODE]: LINK-FAIL rc=$rc"
  head -3 /tmp/pclink_err.txt
  exit 1
fi
if [ -n "$EXPECT" ]; then
  GOT=$("$OUT")
  if [ "$GOT" != "$EXPECT" ]; then
    echo "pclink[$PC/$MODE]: RUN-MISMATCH got=[$GOT] want=[$EXPECT]"
    exit 1
  fi
fi
echo "pclink[$PC/$MODE]: OK"
