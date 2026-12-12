#!/usr/bin/env sh
set -eu
. ./.gcpkg/inject/gcpkg-env.sh
# Collect store site-packages into PYTHONPATH from injected dependency prefixes.
OLD_IFS="$IFS"
IFS=":"
for p in ${GCPKG_PREFIX_PATH:-}; do
  if [ -d "$p/lib/python3/site-packages" ]; then
    PYTHONPATH="$p/lib/python3/site-packages${PYTHONPATH:+:$PYTHONPATH}"
  fi
done
IFS="$OLD_IFS"
export PYTHONPATH
python3 src/render_markdown.py
