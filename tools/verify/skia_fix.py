#!/usr/bin/env python3
"""skia_fix.py — catalog restructure + dependency truth-up for ports/skia--google.

Phase 1 (structural):
  * merge pathops-coincidence + pathops-topology -> pathops-engine
    (the SkPathOps core state machine is ONE cohesive atom per
    ATOMIC_GRANULARITY.md §3: file-level SCC with 39<->19 mutual strong refs)
  * move src/core/SkOverdrawCanvas.cpp from canvas -> canvas-nway
    (SkOverdrawCanvas IS-A SkNWayCanvas; keeping base+subclass together
    breaks the canvas<->canvas-nway symbol cycle)
  * opts-{ml3,ml4,pipeline} stay separate: ml3/ml4 are arch-gated
    (when: arch: x86_64) runtime-dispatch impls; their mutual coupling with
    the SkOpts dispatch table is an upstream-inherent declared SCC.

Phase 2 (deps): derive complete atom_deps from installed archives' STRONG
symbol references (same rules as an/nmcheck.py / an/edgegen.py) and rewrite
atoms.yaml atom_deps + every atom features.yaml consume_dependencies.

Usage:
  python3 skia_fix.py restructure /home/user/gcpkg
  python3 skia_fix.py deps /home/user/gcpkg /home/user/work/s_skia
"""
import glob
import os
import re
import shutil
import subprocess
import sys
from collections import defaultdict

import yaml

FAM = "skia--google"
WEAK_TYPES = set("WwVvUu")
AGG = "libskia"
CONFIG = "config"

MERGE = {
    # new name -> (member atoms, description, lib_name, cmake_package, cmake_target, pc_name)
    "pathops-engine": (["pathops-coincidence", "pathops-topology"],
        "Skia PathOps boolean path operations engine core (coincidence/winding/common/debug/writer/"
        "contour/segment/span/angle - one cohesive upstream state machine per ATOMIC_GRANULARITY.md §3)",
        "skia_pathops_engine", "SkiaPathopsEngine", "Skia::PathopsEngine", "skia-pathops-engine"),
}
MOVE = [("canvas", "canvas-nway", "src/core/SkOverdrawCanvas.cpp")]
RENAME = {old: new for new, (members, *_ ) in MERGE.items() for old in members}

BUILD_LUA = '-- Declarative atomic build entry (all sources/flags live in `../atoms.yaml`)\nreturn load_local("../_common.lua").atom()\n'
USE_LUA = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "use_lua_template.txt")).read() \
    if os.path.exists(os.path.join(os.path.dirname(os.path.abspath(__file__)), "use_lua_template.txt")) else None

def fam_dir(root):
    return os.path.join(root, "ports", FAM)

def load_catalog(root):
    p = os.path.join(fam_dir(root), "atoms.yaml")
    with open(p) as f:
        return p, yaml.safe_load(f)

def save_catalog(p, d):
    with open(p, "w") as f:
        f.write("# Strict `ports/curl`-grade Declarative Atomic Catalog for `ports/skia--google/*` (Schema 1).\n"
                "# ZERO coarse buckets, ZERO vendored 3rd-party code, real inter-atom consume_dependencies.\n"
                "# Atom file counts follow SEMANTIC COHESION (ATOMIC_GRANULARITY.md §3): a tightly-coupled\n"
                "# upstream state machine is ONE atom even across many files (e.g. pathops-engine), while\n"
                "# unrelated functions are separate atoms even when tiny. Never bucket by module, never\n"
                "# mechanically shred a cohesive unit into fragments without independent soft use.\n")
        yaml.dump(d, f, sort_keys=False, width=10**6, allow_unicode=True)

def atom_feature_yaml(name, a, deps):
    src = a.get("sources", [])
    desc = a.get("description", "")
    doc = {
        "schema": 2,
        "port": f"ports/{FAM}/{name}",
        "version": "148.0.0",
        "version_range": "130.0.0..160.99.99",
        "license": "BSD-3-Clause",
        "homepage": "https://skia.org",
        "description": desc,
        "abi_surface": "cpp",
        "compat_ring": 1,
        "default_mode": "source",
        "no_example_reason": f"Skia single-concept atomic unit ({name}); examples are paused (P3) per docs/ROADMAP.md.",
        "modes": {
            "source": {
                "source": {
                    "url": "https://github.com/google/skia/archive/13ffba253fc7854fd3b34f67c82dfb2418dc2944.tar.gz",
                    "sha256": "70f9e41774095aaa35f3bf774d90f289a61a8ca0e25f3ecdbe9dac8e34a61665",
                    "strip": 1,
                    "extract_paths": ["*/" + s for s in src],
                },
                "build_dependencies": [
                    "plugins/acquire/http-tar",
                    "plugins/toolchain/c-toolchain",
                    "plugins/recipe",
                ],
                "consume_dependencies": [f"ports/{FAM}/{CONFIG}"] + [f"ports/{FAM}/{d}" for d in deps],
                "runtime_dependencies": [],
            }
        },
        "features": {},
    }
    # preserve arch-gated atoms (when: arch: x86_64 etc.)
    if a.get("when"):
        doc["modes"]["source"]["when"] = a["when"]
    return yaml.dump(doc, sort_keys=False, width=10**6, allow_unicode=True)

def restructure(root):
    cat_path, d = load_catalog(root)
    atoms = d["atoms"]

    # 1. merge atoms
    for new, (members, desc, lib, cmpkg, cmtgt, pc) in MERGE.items():
        assert new not in atoms, new
        srcs, deps, sh = [], [], []
        for m in members:
            ent = atoms.pop(m)
            for s in ent.get("sources", []):
                if s not in srcs:
                    srcs.append(s)
            for dd in ent.get("atom_deps", []) or []:
                if dd not in deps and dd not in members and dd != new:
                    deps.append(dd)
            for h in ent.get("standalone_headers", []) or []:
                if h not in sh:
                    sh.append(h)
        atoms[new] = {
            "lib_name": lib,
            "cmake_package": cmpkg,
            "cmake_target": cmtgt,
            "pc_name": pc,
            "description": desc,
            "sources": srcs,
        }
        if deps:
            atoms[new]["atom_deps"] = deps
        if sh:
            atoms[new]["standalone_headers"] = sh

    # 2. move files between atoms
    for src_atom, dst_atom, path in MOVE:
        sa, da = atoms[src_atom], atoms[dst_atom]
        sa["sources"] = [s for s in sa["sources"] if s != path]
        if path not in da["sources"]:
            da["sources"].append(path)
        da["description"] = "Skia SkNWayCanvas and SkOverdrawCanvas canvas multiplexers (base+subclass cohesive pair)"

    # 3. libskia_atoms_order
    order = d.get("libskia_atoms_order") or []
    new_order = []
    for n in order:
        nn = RENAME.get(n, n)
        if nn not in new_order:
            new_order.append(nn)
    d["libskia_atoms_order"] = new_order

    # 4. save catalog
    save_catalog(cat_path, d)

    # 5. per-atom dirs
    fd = fam_dir(root)
    for old in RENAME:
        p = os.path.join(fd, old)
        if os.path.isdir(p):
            shutil.rmtree(p)
    for new in list(MERGE) :
        p = os.path.join(fd, new)
        os.makedirs(p, exist_ok=True)
        with open(os.path.join(p, "build.lua"), "w") as f:
            f.write(BUILD_LUA)
    # use.lua: copy from a sibling for merged dirs
    sample_use = os.path.join(fd, "md5", "use.lua")
    for new in MERGE:
        shutil.copy(sample_use, os.path.join(fd, new, "use.lua"))
    # rewrite features.yaml for merged + moved atoms (deps unchanged for now)
    for name in list(MERGE) + [a for pair in MOVE for a in pair[:2]]:
        ent = atoms[name]
        deps = [x for x in (ent.get("atom_deps") or [])]
        with open(os.path.join(fd, name, "features.yaml"), "w") as f:
            f.write(atom_feature_yaml(name, ent, deps))

    # 6. rewrite references in libskia/features.yaml + family features if needed
    for rel in ("libskia/features.yaml", "features.yaml"):
        p = os.path.join(fd, rel)
        if not os.path.exists(p):
            continue
        txt = open(p).read()
        orig = txt
        txt = txt.replace("strict <=5-file single-concept atoms (zero atom C++ recompilation)",
                          "single-concept semantic atoms per ATOMIC_GRANULARITY.md §3 (zero atom C++ recompilation)")
        # merge consume list entries: drop members, keep one pathops-engine at first member position
        for new, (members, *_ ) in MERGE.items():
            first = members[0]
            lines = txt.splitlines(keepends=True)
            out, inserted = [], False
                    # pattern: '    - ports/skia--google/<member>'
            for ln in lines:
                m = re.match(r"^(\s*)- ports/%s/(\S+)\s*$" % re.escape(FAM), ln)
                if m and m.group(2) in members:
                    if not inserted:
                        out.append(f"{m.group(1)}- ports/{FAM}/{new}\n")
                        inserted = True
                    continue
                out.append(ln)
            txt = "".join(out)
        if txt != orig:
            open(p, "w").write(txt)
            print(f"updated {rel}")
    print("restructure complete:",
          f"{len(atoms)} atoms in catalog")

def is_comdat(s):
    return s.startswith("DW.ref.") or s in ("__gxx_personality_v0",)

def nm_syms(path):
    defined, undefined = {}, set()
    out = subprocess.run(["nm", "--defined-only", "-g", path],
                         capture_output=True, text=True, check=False).stdout
    for line in out.splitlines():
        parts = line.split()
        if len(parts) >= 3:
            defined.setdefault(parts[-1], parts[-2][-1])
    out2 = subprocess.run(["nm", "-u", "-g", path],
                          capture_output=True, text=True, check=False).stdout
    for line in out2.splitlines():
        parts = line.split()
        if len(parts) >= 2:
            undefined.add(parts[-1])
    return defined, undefined

def deps(root, store):
    """Derive complete atom_deps from installed archives and rewrite the catalog."""
    cat_path, d = load_catalog(root)
    atoms = d["atoms"]
    pkg_root = os.path.join(store, "pkg")

    # map store pkg dirs -> NEW atom names (store may still be old-split)
    defined_by, refs_by = {}, {}
    for pd in sorted(glob.glob(os.path.join(pkg_root, "ports__" + FAM + "__*"))):
        base = os.path.basename(pd)
        m = re.match(r"^(.*)-\d[^-]*-[^-]+$", base[len("ports__" + FAM + "__"):])
        if not m:
            continue
        atom = RENAME.get(m.group(1), m.group(1))
        defined, undefined = {}, set()
        for lib in sorted(glob.glob(os.path.join(pd, "lib", "*.a"))):
            dd, uu = nm_syms(lib)
            defined.update(dd)
            undefined |= uu
        # merge symbol sets across renamed members
        if atom in defined_by:
            defined_by[atom].update(defined)
            refs_by[atom] |= (undefined - set(defined))
        else:
            defined_by[atom] = defined
            refs_by[atom] = undefined - set(defined)

    sym_owner = {}
    for atom, syms in defined_by.items():
        if atom == AGG:
            continue
        for s, t in syms.items():
            if t not in WEAK_TYPES and not is_comdat(s):
                sym_owner.setdefault(s, set()).add(atom)

    derived = defaultdict(set)
    for atom, refs in refs_by.items():
        for s in refs:
            for owner in sym_owner.get(s, ()):
                if owner != atom:
                    derived[atom].add(owner)

    # moved-file fixup: SkOverdrawCanvas.cpp moved canvas -> canvas-nway; its
    # SkNWayCanvas references become intra-atom. Drop the stale reverse edge.
    derived.get("canvas", set()).discard("canvas-nway")

    fd = fam_dir(root)
    # Build-order DAG: the gcpkg planner forbids cyclic consume_dependencies
    # (E_DEPENDENCY_CYCLE). Upstream-inherent SCCs (SkOpts runtime dispatch:
    # ml3/ml4 <-> SkOpts.cpp) are declared FULLY in atoms.yaml atom_deps (the
    # pkg-config link closure, which tolerates cycles) and reduced to a DAG in
    # features.yaml consume_dependencies (build ordering) via DFS back-edge
    # removal. The dropped edges become a documented LINKSET reality.
    full = {}
    for name in atoms:
        old = atoms[name].get("atom_deps") or []
        old_names = [x for x in old if isinstance(x, str)]
        preserved = [x for x in old if isinstance(x, dict)]
        merged_set = (set(derived.get(name, set())) | set(old_names)) - {name, AGG, CONFIG}
        full[name] = sorted(merged_set)

    back_edges = set()
    color = {}
    def dfs(u):
        color[u] = 1
        for v in full.get(u, ()):
            if v not in full:
                continue
            if color.get(v) == 1:
                back_edges.add((u, v))
            elif color.get(v, 0) == 0:
                dfs(v)
        color[u] = 2
    for n in sorted(full):
        if color.get(n, 0) == 0:
            dfs(n)

    changed = 0
    for name, ent in atoms.items():
        preserved = [x for x in (ent.get("atom_deps") or []) if isinstance(x, dict)]
        merged = full[name] + preserved
        ent["atom_deps"] = merged
        dag = [x for x in full[name] if (name, x) not in back_edges]
        # rewrite features.yaml consume deps (DAG)
        p = os.path.join(fd, name, "features.yaml")
        if os.path.exists(p):
            txt = open(p).read()
            doc = yaml.safe_load(txt)
            src_ent = doc["modes"]["source"]
            cons = [f"ports/{FAM}/{CONFIG}"]
            for x in dag:
                cons.append(f"ports/{FAM}/{x}")
            for x in preserved:
                cons.append(x)
            src_ent["consume_dependencies"] = cons
            with open(p, "w") as f:
                yaml.dump(doc, f, sort_keys=False, width=10**6, allow_unicode=True)
            changed += 1
    save_catalog(cat_path, d)
    print(f"deps rewritten for {changed} atoms; DAG back-edges dropped: {sorted(back_edges)}")

if __name__ == "__main__":
    cmd = sys.argv[1]
    if cmd == "restructure":
        restructure(sys.argv[2])
    elif cmd == "deps":
        deps(sys.argv[2], sys.argv[3])
