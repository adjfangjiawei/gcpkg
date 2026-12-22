#!/usr/bin/env python3
"""dist_partition_audit.py — verify a facts.yaml `components:` map is a perfect
partition of a distribution tree (every file owned by exactly one component,
no overlaps, no orphans).

Usage:
    dist_partition_audit.py <facts.yaml> <dist-root> [--skip-prefix __]

dist-root = extracted release tree (e.g. the PyPI ziglang wheel payload).
Exit 0 iff uncovered == 0 and overlaps == 0.
"""
import hashlib
import os
import sys

import yaml


def fileset(root, skip_prefix=None):
    out = {}
    for dirpath, dirs, files in os.walk(root):
        for f in files:
            p = os.path.relpath(os.path.join(dirpath, f), root)
            if skip_prefix and p.startswith(skip_prefix):
                continue
            out[p] = hashlib.sha256(open(os.path.join(dirpath, f), "rb").read()).hexdigest()
    return out


def main():
    if len(sys.argv) < 3:
        print(__doc__)
        return 2
    facts_path, root = sys.argv[1], sys.argv[2]
    skip = "__"
    if "--skip-prefix" in sys.argv:
        skip = sys.argv[sys.argv.index("--skip-prefix") + 1]
    comps = yaml.safe_load(open(facts_path))["components"]
    owned = {}
    overlaps = []
    for cname, cspec in comps.items():
        for ep in cspec.get("extract_paths", []):
            ep = ep.rstrip("/")
            base = os.path.join(root, ep)
            hits = set()
            if os.path.isfile(base):
                hits.add(ep)
            elif os.path.isdir(base):
                for dirpath, dirs, files in os.walk(base):
                    for f in files:
                        hits.add(os.path.relpath(os.path.join(dirpath, f), root))
            for h in hits:
                if h in owned and owned[h] != cname:
                    overlaps.append((h, owned[h], cname))
                owned[h] = cname
    payload = fileset(root, skip_prefix=skip)
    uncovered = sorted(set(payload) - set(owned))
    absent = sorted(set(owned) - set(payload))
    print(f"components: {len(comps)}  payload: {len(payload)}  covered: {len(set(owned) & set(payload))}")
    print(f"UNCOVERED: {len(uncovered)}  CLAIMED-BUT-ABSENT: {len(absent)}  OVERLAPS: {len(overlaps)}")
    for u in uncovered[:20]:
        print("  -", u)
    for a in absent[:20]:
        print("  +", a)
    for o in overlaps[:20]:
        print("  x", o)
    return 0 if not uncovered and not overlaps else 1


if __name__ == "__main__":
    raise SystemExit(main())
