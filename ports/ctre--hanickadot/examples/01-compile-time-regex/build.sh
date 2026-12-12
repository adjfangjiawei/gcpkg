#!/usr/bin/env sh
set -eu
. ./.gcpkg/inject/gcpkg-env.sh
mkdir -p .gcpkg/build
if command -v pkg-config >/dev/null 2>&1 && pkg-config --exists ctre; then
  PC_FLAGS="$(pkg-config --cflags --libs ctre)"
  # shellcheck disable=SC2086
  ${CXX:-clang++} -std=c++20 -O2 src/main.cpp $PC_FLAGS -fuse-ld=lld -o .gcpkg/build/ctre_01_compile_time_regex
else
  # shellcheck disable=SC2086
  ${CXX:-clang++} -std=c++20 -O2 ${GCPKG_CPPFLAGS:-} src/main.cpp ${GCPKG_LDFLAGS:-} ${GCPKG_LDLIBS:-} -fuse-ld=lld -o .gcpkg/build/ctre_01_compile_time_regex
fi
