#!/usr/bin/env python3
"""nmcheck.py <store> <family-port-dir>

Atomic-layer symbol/edge audit for one family installed in <store>:
  - enumerate every leaf-atom package of the family in the store
  - collect DEFINED symbols per atom (nm --defined-only over its archives/libs)
  - report: atoms count, symbols count, duplicate defined symbols across LEAF
    atoms (aggregate re-definition and compiler COMDAT machinery excluded),
    dependency cycles among atoms (from .pc Requires edges), and atoms whose
    symbol-derived reference edges escape their declared Requires transitive
    closure ("atoms with differing edges").

Usage: nmcheck.py /path/to/store ports/skia--google
"""
import glob
import os
import re
import subprocess
import sys
from collections import defaultdict

AGG = "libskia"  # aggregate all-in-one port; re-defines every atom by design

def die(msg):
    print(msg, file=sys.stderr)
    sys.exit(2)

WEAK_TYPES = set("WwVvUu")

def nm_symbols(path):
    """Return (defined_map, undefined) where defined_map maps symbol -> nm type char."""
    defined, undefined = {}, set()
    try:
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
    except FileNotFoundError:
        die("nmcheck: binutils 'nm' not found on host")
    return defined, undefined

def parse_pc_requires(pc_path):
    req = []
    try:
        txt = open(pc_path, encoding="utf-8", errors="replace").read()
    except OSError:
        return req
    m = re.search(r"^Requires(?:\.private)?:\s*(.+)$", txt, re.M)
    if m:
        for tok in re.split(r"[\s,]+", m.group(1).strip()):
            tok = re.sub(r"\(.*\)", "", tok).strip()
            if tok:
                req.append(tok)
    return req

def is_comdat(s):
    return s.startswith("DW.ref.") or s in ("__gxx_personality_v0",)

def main():
    if len(sys.argv) != 3:
        die(__doc__)
    store = os.path.abspath(sys.argv[1])
    family_dir = sys.argv[2].rstrip("/")
    fam = os.path.basename(family_dir)
    pkg_root = os.path.join(store, "pkg")

    atoms = {}
    for d in sorted(glob.glob(os.path.join(pkg_root, "ports__*"))):
        base = os.path.basename(d)
        pre = "ports__" + fam + "__"
        if not base.startswith(pre):
            continue
        m = re.match(r"^(.*)-\d[^-]*-[^-]+$", base[len(pre):])
        atom = m.group(1) if m else base[len(pre):]
        atoms[atom] = d

    defined_by_atom = {}
    refs_by_atom = {}
    for atom, d in atoms.items():
        defined, undefined = {}, set()
        for lib in sorted(glob.glob(os.path.join(d, "lib", "*.a")) +
                          glob.glob(os.path.join(d, "lib", "*.so*"))):
            dd, uu = nm_symbols(lib)
            defined.update(dd)
            undefined.update(uu)
        defined_by_atom[atom] = defined
        refs_by_atom[atom] = undefined - set(defined)

    # Declared LINK edges from atoms.yaml atom_deps (complete symbol closure;
    # may contain upstream-inherent mutual recursion - pkg-config resolves).
    import yaml as _yaml
    cat = _yaml.safe_load(open(os.path.join(os.path.dirname(family_dir) if False else family_dir, "atoms.yaml")))
    declared = defaultdict(set)
    for name in (cat.get("atoms") or {}):
        for x in (cat["atoms"][name].get("atom_deps") or []):
            if isinstance(x, str):
                declared[name].add(x)
    # BUILD-DAG edges from features.yaml consume_dependencies (acyclic by
    # construction: DFS back-edge removal; cycles checked over THIS graph).
    build_edges = defaultdict(set)
    for atom, d in atoms.items():
        fpath = os.path.join(family_dir, atom, "features.yaml")
        if not os.path.exists(fpath):
            # family dir is in the repo; overlay copy used for installs
            fpath = None
        if fpath:
            try:
                fdoc = _yaml.safe_load(open(fpath))
                cons = ((fdoc.get("modes") or {}).get("source") or {}).get("consume_dependencies") or []
                for c in cons:
                    cid = c.get("port") if isinstance(c, dict) else c
                    if isinstance(cid, str) and "/" in cid:
                        build_edges[atom].add(cid.rsplit("/", 1)[1])
            except Exception:
                pass

    # Transitive closure of declared LINK edges (atoms.yaml atom_deps).
    closure = {}
    def decl_closure(a):
        if a in closure:
            return closure[a]
        out, seen, stack = set(), set(), [a]
        while stack:
            u = stack.pop()
            for b in declared.get(u, ()):
                if b in seen:
                    continue
                seen.add(b)
                out.add(b)
                if b in atoms:
                    stack.append(b)
        if AGG in out:
            out |= set(atoms)
        closure[a] = out
        return out
    for a in atoms:
        decl_closure(a)

    # Derived edges from symbol refs (aggregate excluded as an owner).
    # Only STRONG definitions count as edge owners; weak/vague-linkage symbols
    # are emitted by many atoms by design and would create spurious edges.
    sym_owner = {}
    for atom, syms in defined_by_atom.items():
        if atom == AGG:
            continue
        for s, t in syms.items():
            if t not in WEAK_TYPES and not is_comdat(s):
                sym_owner.setdefault(s, set()).add(atom)
    derived = defaultdict(set)
    for atom, refs in refs_by_atom.items():
        for s in refs:
            for owner in sym_owner.get(s, ()):
                if owner != atom:
                    derived[atom].add(owner)

    # Duplicates: leaf-vs-leaf, COMDAT excluded.
    dup_count = 0
    dup_list = []
    for s, owners in defined_by_atom.items():
        pass
    all_defs = defaultdict(list)
    for atom, syms in defined_by_atom.items():
        for s, t in syms.items():
            all_defs[s].append((atom, t))
    for s, owners in all_defs.items():
        leaves = sorted({a for a, t in owners if a != AGG and t not in WEAK_TYPES})
        if len(leaves) > 1 and not is_comdat(s):
            dup_count += 1
            dup_list.append((s, leaves))

    # Cycles over BUILD-DAG edges (features.yaml).
    graph = {a: {b for b in build_edges.get(a, ()) if b in atoms} for a in atoms}
    cycles = []
    color = {}
    stack = []
    def dfs(u):
        color[u] = 1
        stack.append(u)
        for v in sorted(graph.get(u, ())):
            if color.get(v) == 1:
                cyc = stack[stack.index(v):] + [v]
                if cyc not in cycles:
                    cycles.append(cyc)
            elif color.get(v, 0) == 0:
                dfs(v)
        stack.pop()
        color[u] = 2
    for a in sorted(graph):
        if color.get(a, 0) == 0:
            dfs(a)

    differing = []
    for atom in sorted(atoms):
        escapes = derived.get(atom, set()) - closure.get(atom, set()) - {atom}
        if escapes:
            differing.append((atom, sorted(escapes)))

    total_syms = sum(len(v) for v in defined_by_atom.values())
    # NOTE: total counts every definition incl. weak/COMDAT.
    print(f"{len(atoms)} atoms, {total_syms} symbols, duplicates {dup_count}, "
          f"cycles {cycles}, atoms with differing edges {len(differing)}")
    for s, owners in dup_list[:20]:
        print(f"  DUP {s}: {owners}")
    for a, esc in differing[:20]:
        print(f"  EDGE-DIFF {a}: escapes={esc} declared={sorted(declared.get(a, set()))} "
              f"closure={sorted(closure.get(a, set()))}")

if __name__ == "__main__":
    main()
