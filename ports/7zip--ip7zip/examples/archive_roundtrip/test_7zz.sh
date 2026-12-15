#!/usr/bin/env sh
set -eu
BIN="${SEVENZ_BIN:-7zz}"
TMP="${TMPDIR:-/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/examples}/gcpkg-7zz-example-$$"
mkdir -p "$TMP/in" "$TMP/out7z" "$TMP/outzip"
printf "gcpkg-7zip-roundtrip-ok\n" > "$TMP/in/hello.txt"
"$BIN" a -y "$TMP/test.7z" "$TMP/in/hello.txt" >/dev/null
"$BIN" x -y "-o$TMP/out7z" "$TMP/test.7z" >/dev/null
grep -q "gcpkg-7zip-roundtrip-ok" "$TMP/out7z/hello.txt"
"$BIN" a -tzip -y "$TMP/test.zip" "$TMP/in/hello.txt" >/dev/null
"$BIN" x -y "-o$TMP/outzip" "$TMP/test.zip" >/dev/null
grep -q "gcpkg-7zip-roundtrip-ok" "$TMP/outzip/hello.txt"
rm -rf "$TMP"
echo "7zz roundtrip 7z+zip PASS"
