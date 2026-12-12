#!/usr/bin/env sh
set -eu
. ./.gcpkg/inject/gcpkg-env.sh
mkdir -p .gcpkg/build
if command -v pkg-config >/dev/null 2>&1 && pkg-config --exists catch2-core; then
  PC_FLAGS="$(pkg-config --cflags --libs catch2-core)"
  # shellcheck disable=SC2086
  ${CXX:-clang++} -std=c++17 -O2 src/main.cpp $PC_FLAGS -fuse-ld=lld -o .gcpkg/build/catch2_core_01_custom_main_session
else
  # shellcheck disable=SC2086
  ${CXX:-clang++} -std=c++17 -O2 ${GCPKG_CPPFLAGS:-} src/main.cpp ${GCPKG_LDFLAGS:-} ${GCPKG_LDLIBS:-} -fuse-ld=lld -o .gcpkg/build/catch2_core_01_custom_main_session
fi
