#!/usr/bin/env sh
set -eu
. ./.gcpkg/inject/gcpkg-env.sh
mkdir -p .gcpkg/build
if command -v pkg-config >/dev/null 2>&1 && pkg-config --exists cjson-utils; then
  PC_FLAGS="$(pkg-config --cflags --libs cjson-utils)"
  # shellcheck disable=SC2086
  ${CC:-clang} -std=c11 -O2 src/main.c $PC_FLAGS -fuse-ld=lld -o .gcpkg/build/cjson_utils_01_json_pointer_and_patch
else
  # shellcheck disable=SC2086
  ${CC:-clang} -std=c11 -O2 ${GCPKG_CPPFLAGS:-} src/main.c ${GCPKG_LDFLAGS:-} ${GCPKG_LDLIBS:-} -fuse-ld=lld -o .gcpkg/build/cjson_utils_01_json_pointer_and_patch
fi
