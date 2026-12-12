#!/usr/bin/env sh
set -eu
. ./.gcpkg/inject/gcpkg-env.sh
mkdir -p .gcpkg/build
PC_FLAGS="$(pkg-config --cflags --libs boringssl_decrepit boringssl_pki boringssl_ssl boringssl_crypto)"
# shellcheck disable=SC2086
${CXX:-clang++} -std=c++17 -O2 src/main.cpp $PC_FLAGS -fuse-ld=lld -o .gcpkg/build/boringssl_umbrella_demo
