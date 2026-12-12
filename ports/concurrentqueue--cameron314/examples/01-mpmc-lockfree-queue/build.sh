#!/usr/bin/env sh
set -eu
. ./.gcpkg/inject/gcpkg-env.sh
mkdir -p .gcpkg/build
if command -v pkg-config >/dev/null 2>&1 && pkg-config --exists concurrentqueue; then
  PC_FLAGS="$(pkg-config --cflags --libs concurrentqueue)"
  # shellcheck disable=SC2086
  ${CXX:-clang++} -std=c++17 -O2 src/main.cpp $PC_FLAGS -lpthread -fuse-ld=lld -o .gcpkg/build/concurrentqueue_01_mpmc_lockfree_queue
else
  # shellcheck disable=SC2086
  ${CXX:-clang++} -std=c++17 -O2 ${GCPKG_CPPFLAGS:-} src/main.cpp ${GCPKG_LDFLAGS:-} ${GCPKG_LDLIBS:-} -lpthread -fuse-ld=lld -o .gcpkg/build/concurrentqueue_01_mpmc_lockfree_queue
fi
