#!/usr/bin/env sh
set -eu
. ./.gcpkg/inject/gcpkg-env.sh
mkdir -p .gcpkg/build
PC_FLAGS="$(pkg-config --cflags --libs absl_base absl_strings absl_str_format absl_cord absl_flat_hash_map absl_btree absl_status absl_statusor absl_flags absl_flags_parse absl_log absl_log_initialize absl_time absl_synchronization absl_random_random absl_crc32c absl_hash absl_int128)"
# shellcheck disable=SC2086
${CXX:-clang++} -std=c++17 -O2 src/main.cpp $PC_FLAGS -fuse-ld=lld -o .gcpkg/build/abseil_all_modules
