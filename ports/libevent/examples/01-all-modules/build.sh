#!/usr/bin/env sh
set -eu
. ./.gcpkg/inject/gcpkg-env.sh
mkdir -p .gcpkg/build
PC_FLAGS="$(pkg-config --cflags --libs libevent_openssl libevent_pthreads libevent_extra libevent_core)"
# shellcheck disable=SC2086
${CC:-clang} -O2 src/main.c $PC_FLAGS -fuse-ld=lld -o .gcpkg/build/libevent_all_modules_demo
