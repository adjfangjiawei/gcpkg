#!/usr/bin/env sh
set -eu
. ./.gcpkg/inject/gcpkg-env.sh
mkdir -p .gcpkg/build
PC_FLAGS="$(pkg-config --cflags --libs mini_chromium)"
# shellcheck disable=SC2086
${CXX:-clang++} -std=c++20 -O2 src/main.cpp $PC_FLAGS -fuse-ld=lld -o .gcpkg/build/mini_chromium_demo
