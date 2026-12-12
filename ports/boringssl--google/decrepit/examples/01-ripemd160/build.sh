#!/usr/bin/env sh
set -eu
. ./.gcpkg/inject/gcpkg-env.sh
mkdir -p .gcpkg/build
PC_FLAGS="$(pkg-config --cflags --libs boringssl_decrepit)"
# shellcheck disable=SC2086
${CC:-clang} -O2 src/main.c $PC_FLAGS -fuse-ld=lld -o .gcpkg/build/boringssl_decrepit_demo
