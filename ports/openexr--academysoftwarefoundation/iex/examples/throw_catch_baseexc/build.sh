#!/usr/bin/env sh
set -eu
. ./.gcpkg/inject/gcpkg-env.sh
mkdir -p .gcpkg/build
if command -v pkg-config >/dev/null 2>&1 && pkg-config --exists openexr-iex; then
  PC_FLAGS="$(pkg-config --cflags --libs openexr-iex)"
  # shellcheck disable=SC2086
  ${CXX:-clang++} -std=c++17 -O2 main.cpp $PC_FLAGS -fuse-ld=lld -o .gcpkg/build/openexr_iex_throw_catch_baseexc
else
  # shellcheck disable=SC2086
  ${CXX:-clang++} -std=c++17 -O2 ${GCPKG_CPPFLAGS:-} main.cpp ${GCPKG_LDFLAGS:-} ${GCPKG_LDLIBS:-} -fuse-ld=lld -o .gcpkg/build/openexr_iex_throw_catch_baseexc
fi
