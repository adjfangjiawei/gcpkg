#!/usr/bin/env sh
set -eu
[ -f .gcpkg/inject/gcpkg-env.sh ] && . ./.gcpkg/inject/gcpkg-env.sh
pdflatex -interaction=nonstopmode -halt-on-error hello.tex && test -s hello.pdf && echo "texlive umbrella PDF OK"
