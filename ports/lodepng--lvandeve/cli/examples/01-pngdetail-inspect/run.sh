#!/usr/bin/env sh
set -eu
. ./.gcpkg/inject/gcpkg-env.sh
mkdir -p .gcpkg/build/out
python3 src/make_sample_png.py .gcpkg/build/out/sample.png
OUT="$(pngdetail .gcpkg/build/out/sample.png)"
echo "$OUT" | grep -q "2"
echo "pngdetail CLI inspection OK"
