#!/usr/bin/env sh
set -eu
. ./.gcpkg/inject/gcpkg-env.sh
mkdir -p .gcpkg/build
if command -v pkg-config >/dev/null 2>&1 && pkg-config --exists backward-cpp; then
  PC_FLAGS="$(pkg-config --cflags --libs backward-cpp)"
  # shellcheck disable=SC2086
  ${CXX:-clang++} -std=c++17 -O2 src/main.cpp $PC_FLAGS -ldl -fuse-ld=lld -o .gcpkg/build/backward_cpp_02_trace_resolver
else
  # shellcheck disable=SC2086
  ${CXX:-clang++} -std=c++17 -O2 ${GCPKG_CPPFLAGS:-} src/main.cpp ${GCPKG_LDFLAGS:-} ${GCPKG_LDLIBS:-} -ldl -fuse-ld=lld -o .gcpkg/build/backward_cpp_02_trace_resolver
fi
