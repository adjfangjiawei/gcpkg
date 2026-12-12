#!/usr/bin/env sh
set -eu
. ./.gcpkg/inject/gcpkg-env.sh
mkdir -p .gcpkg/build
if command -v pkg-config >/dev/null 2>&1 && pkg-config --exists lmdb-lib; then
  PC_FLAGS="$(pkg-config --cflags --libs lmdb-lib)"
  # shellcheck disable=SC2086
  ${CC:-clang} -std=c11 -O2 main.c $PC_FLAGS -fuse-ld=lld -o .gcpkg/build/lmdb_lib_env_txn_put_get
else
  # shellcheck disable=SC2086
  ${CC:-clang} -std=c11 -O2 ${GCPKG_CPPFLAGS:-} main.c ${GCPKG_LDFLAGS:-} ${GCPKG_LDLIBS:-} -fuse-ld=lld -o .gcpkg/build/lmdb_lib_env_txn_put_get
fi
