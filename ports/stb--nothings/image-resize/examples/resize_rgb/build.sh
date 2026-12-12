#!/usr/bin/env sh
set -eu
. ./.gcpkg/inject/gcpkg-env.sh
mkdir -p .gcpkg/build
if command -v pkg-config >/dev/null 2>&1 && pkg-config --exists stb-image-resize; then
  PC_FLAGS="$(pkg-config --cflags --libs stb-image-resize)"
  # shellcheck disable=SC2086
  ${CC:-clang} -std=c11 -O2 src/main.c $PC_FLAGS -lm -fuse-ld=lld -o .gcpkg/build/stb_image_resize_resize_rgb
else
  # shellcheck disable=SC2086
  ${CC:-clang} -std=c11 -O2 ${GCPKG_CPPFLAGS:-} src/main.c ${GCPKG_LDFLAGS:-} ${GCPKG_LDLIBS:-} -lm -fuse-ld=lld -o .gcpkg/build/stb_image_resize_resize_rgb
fi
