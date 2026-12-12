#!/usr/bin/env sh
set -eu
. ./.gcpkg/inject/gcpkg-env.sh
mkdir -p .gcpkg/build
if command -v pkg-config >/dev/null 2>&1 && pkg-config --exists nlohmann-json; then
  PC_FLAGS="$(pkg-config --cflags --libs nlohmann-json)"
  # shellcheck disable=SC2086
  ${CXX:-clang++} -std=c++17 -O2 main.cpp $PC_FLAGS -fuse-ld=lld -o .gcpkg/build/nlohmann_json_parse_and_dump
else
  # shellcheck disable=SC2086
  ${CXX:-clang++} -std=c++17 -O2 ${GCPKG_CPPFLAGS:-} main.cpp ${GCPKG_LDFLAGS:-} ${GCPKG_LDLIBS:-} -fuse-ld=lld -o .gcpkg/build/nlohmann_json_parse_and_dump
fi
