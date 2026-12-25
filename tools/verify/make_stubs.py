#!/usr/bin/env python3
"""make_stubs.py — regenerate the gcpkg verification stub port tree.

The non-atomized legacy catalog contains N declared port references whose
targets are absent on this host (sources unreachable: ftp.gnu.org, MS hosts,
ziglang.org, ...). `check --policy` and `--formal-test` classify those as
E_DANGLING_DEPENDENCY / E_FORMAL_DANGLING_DEPENDENCY. The accepted remedy
(see docs/PORTS.md) is a stub port tree mounted as an extra ports root:

    gcpkg check --policy atomic --ports <roots>:/path/to/stubs

Usage:
    python3 make_stubs.py <dangling-ids.txt> <out-dir>

Input: one missing port id per line ('ports/<family>' or 'ports/<family>/<unit>').
Each stub is a minimal schema-2 port: features.yaml + build.lua + use.lua.
"""
import os
import sys

FEATURES = """\
schema: 2
port: {pid}
version: "0.0.0"
description: "Verification stub: declared catalog reference placeholder for {pid} (non-atomized legacy catalog; not built on this host)"
artifact_profile: none
default_mode: external
modes:
  external:
    scope: system
    artifact_profile: host
    portable: false
    mutates_host: false
    build_dependencies: []
    runtime_dependencies: []
features: {{}}
"""

BUILD = """\
-- Verification stub behavior: external host placeholder, no artifacts.
return {
    prepare = function(ctx) return {} end,
    build = function(ctx) return {} end,
    install = function(ctx) return {} end,
    verify = function(ctx) return { ok = true } end,
}
"""

USE = """\
-- Verification stub use contract: exposes nothing.
return {
    consume = function(ctx, env, m) return {} end,
    activate = function(ctx, env, m) return {} end,
}
"""


def main() -> int:
    if len(sys.argv) != 3:
        print(__doc__)
        return 2
    ids_path, out_dir = sys.argv[1], sys.argv[2]
    ids = [line.strip() for line in open(ids_path) if line.strip()]
    made = 0
    for pid in ids:
        if not pid.startswith("ports/"):
            print(f"skip (not a ports/* id): {pid}")
            continue
        d = os.path.join(out_dir, pid[len("ports/"):])
        os.makedirs(d, exist_ok=True)
        open(os.path.join(d, "features.yaml"), "w").write(FEATURES.format(pid=pid))
        open(os.path.join(d, "build.lua"), "w").write(BUILD)
        open(os.path.join(d, "use.lua"), "w").write(USE)
        made += 1
    print(f"stubs written: {made} -> {out_dir}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
