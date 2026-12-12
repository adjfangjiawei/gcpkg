#!/usr/bin/env sh
set -eu
. ./.gcpkg/inject/gcpkg-env.sh
mkdir -p .gcpkg/build
if command -v pkg-config >/dev/null 2>&1 && pkg-config --exists miniaudio; then
  PC_FLAGS="$(pkg-config --cflags --libs miniaudio)"
  # shellcheck disable=SC2086
  ${CC:-clang} -std=c11 -O2 src/main.c $PC_FLAGS -lm -lpthread -ldl -fuse-ld=lld -o .gcpkg/build/miniaudio_version_and_waveform
else
  # shellcheck disable=SC2086
  ${CC:-clang} -std=c11 -O2 ${GCPKG_CPPFLAGS:-} src/main.c ${GCPKG_LDFLAGS:-} ${GCPKG_LDLIBS:-} -lm -lpthread -ldl -fuse-ld=lld -o .gcpkg/build/miniaudio_version_and_waveform
fi
