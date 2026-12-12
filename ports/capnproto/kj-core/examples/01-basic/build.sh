#!/usr/bin/env sh
set -eu
. ./.gcpkg/inject/gcpkg-env.sh
mkdir -p .gcpkg/build
if command -v pkg-config >/dev/null 2>&1 && pkg-config --exists capnproto-kj-core; then
  PC_FLAGS="$(pkg-config --cflags --libs capnproto-kj-core)"
  # shellcheck disable=SC2086
  ${CXX:-clang++} -std=c++17 -O2 src/main.cpp $PC_FLAGS -fuse-ld=lld -o .gcpkg/build/capnproto_kj_core_01_basic
else
  # shellcheck disable=SC2086
  ${CXX:-clang++} -std=c++17 -O2 ${GCPKG_CPPFLAGS:-} src/main.cpp ${GCPKG_LDFLAGS:-} ${GCPKG_LDLIBS:-} -fuse-ld=lld -o .gcpkg/build/capnproto_kj_core_01_basic
fi
