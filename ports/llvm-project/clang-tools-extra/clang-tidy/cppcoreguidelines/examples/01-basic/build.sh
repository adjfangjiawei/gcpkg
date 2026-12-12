#!/usr/bin/env sh
set -eu
. ./.gcpkg/inject/gcpkg-env.sh
mkdir -p .gcpkg/build
if command -v pkg-config >/dev/null 2>&1 && pkg-config --exists llvm-project-clang-tools-extra-clang-tidy-cppcoreguidelines; then
  PC_FLAGS="$(pkg-config --cflags --libs llvm-project-clang-tools-extra-clang-tidy-cppcoreguidelines)"
  # shellcheck disable=SC2086
  ${CXX:-clang++} -std=c++17 -O2 src/main.cpp $PC_FLAGS -fuse-ld=lld -o .gcpkg/build/llvm_project_clang_tools_extra_clang_tidy_cppcoreguidelines_01_basic
else
  # shellcheck disable=SC2086
  ${CXX:-clang++} -std=c++17 -O2 ${GCPKG_CPPFLAGS:-} src/main.cpp ${GCPKG_LDFLAGS:-} ${GCPKG_LDLIBS:-} -fuse-ld=lld -o .gcpkg/build/llvm_project_clang_tools_extra_clang_tidy_cppcoreguidelines_01_basic
fi
