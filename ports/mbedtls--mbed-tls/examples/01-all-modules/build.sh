#!/usr/bin/env sh
set -eu
. ./.gcpkg/inject/gcpkg-env.sh
mkdir -p .gcpkg/build
PC_FLAGS="$(pkg-config --cflags --libs mbedtls)"
# shellcheck disable=SC2086
${CC:-clang} -std=c99 -O2 src/main.c $PC_FLAGS -fuse-ld=lld -o .gcpkg/build/mbedtls_all_modules_demo
