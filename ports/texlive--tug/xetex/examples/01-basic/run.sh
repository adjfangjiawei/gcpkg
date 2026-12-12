#!/usr/bin/env sh
set -eu
[ -f .gcpkg/inject/gcpkg-env.sh ] && . ./.gcpkg/inject/gcpkg-env.sh
xetex -interaction=nonstopmode -halt-on-error hello.tex && test -s hello.pdf && echo "xetex PDF OK"
