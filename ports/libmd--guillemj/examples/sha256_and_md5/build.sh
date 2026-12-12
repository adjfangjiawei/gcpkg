#!/usr/bin/env sh
set -eu
. ./.gcpkg/inject/gcpkg-env.sh
mkdir -p .gcpkg/build
if command -v pkg-config >/dev/null 2>&1 && pkg-config --exists libmd; then
  PC_FLAGS="$(pkg-config --cflags --libs libmd)"
  # shellcheck disable=SC2086
  ${CC:-clang} -std=c11 -O2 main.c $PC_FLAGS -fuse-ld=lld -o .gcpkg/build/libmd_sha256_and_md5
else
  # shellcheck disable=SC2086
  ${CC:-clang} -std=c11 -O2 ${GCPKG_CPPFLAGS:-} main.c ${GCPKG_LDFLAGS:-} ${GCPKG_LDLIBS:-} -fuse-ld=lld -o .gcpkg/build/libmd_sha256_and_md5
fi
