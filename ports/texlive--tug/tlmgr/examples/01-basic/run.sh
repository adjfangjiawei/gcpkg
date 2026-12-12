#!/usr/bin/env sh
set -eu
[ -f .gcpkg/inject/gcpkg-env.sh ] && . ./.gcpkg/inject/gcpkg-env.sh
tlmgr --version | grep -qi "tlmgr" && echo "tlmgr CLI OK"
