#!/usr/bin/env sh
set -eu
[ -f .gcpkg/inject/gcpkg-env.sh ] && . ./.gcpkg/inject/gcpkg-env.sh
dvisvgm --version | grep -qi "dvisvgm" && echo "dvisvgm CLI OK"
