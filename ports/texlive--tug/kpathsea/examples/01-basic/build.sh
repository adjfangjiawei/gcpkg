#!/usr/bin/env sh
set -eu
[ -f .gcpkg/inject/gcpkg-env.sh ] && . ./.gcpkg/inject/gcpkg-env.sh
CC="${CC:-clang}"
if command -v pkg-config >/dev/null 2>&1 && pkg-config --exists kpathsea; then
  "$CC" src/main.c $(pkg-config --cflags --libs kpathsea) -o kpathsea_example
else
  "$CC" ${GCPKG_CPPFLAGS:-} src/main.c ${GCPKG_LDFLAGS:-} ${GCPKG_LDLIBS:-} -lkpathsea -o kpathsea_example
fi
./kpathsea_example
