#!/usr/bin/env sh
set -eu
. ./.gcpkg/inject/gcpkg-env.sh
mkdir -p .gcpkg/build
if command -v pkg-config >/dev/null 2>&1 && pkg-config --exists sokol-fetch; then
  PC_FLAGS="$(pkg-config --cflags --libs sokol-fetch)"
  # shellcheck disable=SC2086
  ${CC:-clang} -std=c11 -O2 src/main.c $PC_FLAGS -lpthread -fuse-ld=lld -o .gcpkg/build/sokol_fetch_setup_shutdown
else
  # shellcheck disable=SC2086
  ${CC:-clang} -std=c11 -O2 ${GCPKG_CPPFLAGS:-} src/main.c ${GCPKG_LDFLAGS:-} ${GCPKG_LDLIBS:-} -lpthread -fuse-ld=lld -o .gcpkg/build/sokol_fetch_setup_shutdown
fi
