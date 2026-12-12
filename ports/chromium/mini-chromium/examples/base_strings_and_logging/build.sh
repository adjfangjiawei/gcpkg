#!/usr/bin/env sh
set -eu
. ./.gcpkg/inject/gcpkg-env.sh
mkdir -p .gcpkg/build
if command -v pkg-config >/dev/null 2>&1 && pkg-config --exists chromium-mini-chromium; then
  PC_FLAGS="$(pkg-config --cflags --libs chromium-mini-chromium)"
  # shellcheck disable=SC2086
  ${CXX:-clang++} -std=c++20 -O2 main.cpp $PC_FLAGS -fuse-ld=lld -o .gcpkg/build/chromium_mini_chromium_base_strings_and_logging
else
  # shellcheck disable=SC2086
  ${CXX:-clang++} -std=c++20 -O2 ${GCPKG_CPPFLAGS:-} main.cpp ${GCPKG_LDFLAGS:-} ${GCPKG_LDLIBS:-} -fuse-ld=lld -o .gcpkg/build/chromium_mini_chromium_base_strings_and_logging
fi
