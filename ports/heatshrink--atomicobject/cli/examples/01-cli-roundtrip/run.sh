#!/usr/bin/env sh
set -eu
. ./.gcpkg/inject/gcpkg-env.sh
mkdir -p .gcpkg/build/out
python3 -c 'open(".gcpkg/build/out/input.txt", "w").write("gcpkg-heatshrink-lzss-cli-roundtrip\n" * 20)'
heatshrink -e .gcpkg/build/out/input.txt .gcpkg/build/out/input.hs
heatshrink -d .gcpkg/build/out/input.hs .gcpkg/build/out/output.txt
cmp .gcpkg/build/out/input.txt .gcpkg/build/out/output.txt
echo "heatshrink CLI roundtrip OK"
