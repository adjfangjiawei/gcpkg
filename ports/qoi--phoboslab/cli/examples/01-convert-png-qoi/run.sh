#!/usr/bin/env sh
set -eu
. ./.gcpkg/inject/gcpkg-env.sh
mkdir -p .gcpkg/build/out
python3 src/make_sample_qoi.py .gcpkg/build/out/sample.qoi
qoiconv .gcpkg/build/out/sample.qoi .gcpkg/build/out/sample.png
qoiconv .gcpkg/build/out/sample.png .gcpkg/build/out/roundtrip.qoi
python3 -c '
png = open(".gcpkg/build/out/sample.png", "rb").read(8)
qoi = open(".gcpkg/build/out/roundtrip.qoi", "rb").read(4)
assert png == b"\x89PNG\r\n\x1a\n", png
assert qoi == b"qoif", qoi
print("qoiconv QOI -> PNG -> QOI roundtrip OK")
'
