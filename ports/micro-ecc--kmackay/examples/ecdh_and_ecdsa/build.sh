#!/usr/bin/env sh
set -eu
. ./.gcpkg/inject/gcpkg-env.sh
mkdir -p .gcpkg/build
if command -v pkg-config >/dev/null 2>&1 && pkg-config --exists micro-ecc; then
  PC_FLAGS="$(pkg-config --cflags --libs micro-ecc)"
  # shellcheck disable=SC2086
  ${CC:-clang} -std=c11 -O2 src/main.c $PC_FLAGS -fuse-ld=lld -o .gcpkg/build/micro_ecc_ecdh_and_ecdsa
else
  # shellcheck disable=SC2086
  ${CC:-clang} -std=c11 -O2 ${GCPKG_CPPFLAGS:-} src/main.c ${GCPKG_LDFLAGS:-} ${GCPKG_LDLIBS:-} -fuse-ld=lld -o .gcpkg/build/micro_ecc_ecdh_and_ecdsa
fi
