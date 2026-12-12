#!/usr/bin/env sh
set -eu
. ./.gcpkg/inject/gcpkg-env.sh
mkdir -p .gcpkg/build
PC_FLAGS="$(pkg-config --cflags --libs picohttpparser)"
# shellcheck disable=SC2086
${CC:-clang} -std=c11 -O2 main.c $PC_FLAGS -fuse-ld=lld -o .gcpkg/build/picohttpparser_parse_http_req
