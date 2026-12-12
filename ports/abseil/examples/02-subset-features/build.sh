#!/usr/bin/env sh
set -eu
. ./.gcpkg/inject/gcpkg-env.sh
mkdir -p .gcpkg/build
PC_FLAGS="$(pkg-config --cflags --libs absl_strings absl_cord absl_flat_hash_map absl_statusor)"
# shellcheck disable=SC2086
${CXX:-clang++} -std=c++17 -O2 src/main.cpp $PC_FLAGS -fuse-ld=lld -o .gcpkg/build/abseil_subset_features
