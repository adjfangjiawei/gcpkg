#!/usr/bin/env sh
set -eu
. ./.gcpkg/inject/gcpkg-env.sh
mkdir -p .gcpkg/build
if command -v pkg-config >/dev/null 2>&1 && pkg-config --exists imgui-opengl3; then
  PC_FLAGS="$(pkg-config --cflags --libs imgui-opengl3)"
  # shellcheck disable=SC2086
  ${CXX:-clang++} -std=c++17 -O2 main.cpp $PC_FLAGS -fuse-ld=lld -o .gcpkg/build/imgui_opengl3_basic
else
  # shellcheck disable=SC2086
  ${CXX:-clang++} -std=c++17 -O2 ${GCPKG_CPPFLAGS:-} main.cpp ${GCPKG_LDFLAGS:-} ${GCPKG_LDLIBS:-} -fuse-ld=lld -o .gcpkg/build/imgui_opengl3_basic
fi
