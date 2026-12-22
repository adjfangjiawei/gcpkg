#!/usr/bin/env python3
"""edgegen.py <store> <atoms.yaml>

Derive true inter-atom dependency edges for the skia catalog:
  - read every leaf atom's archive from <store>, collect STRONG defined syms
    and undefined refs (same rules as an/nmcheck.py)
  - derived direct edge A->B when A references a strongly-owned symbol of B
  - transitive-reduce, detect SCCs (cycles), and print:
      * CYCLES section (SCCs with >1 atom)
      * EDGES: python dict {atom: [deps...]} ready for atoms.yaml atom_deps

Edge policy in the presence of SCCs: all edges are reported as derived; the
caller decides how to declare them (a declared cycle is resolvable by
pkg-config, but the nmcheck acceptance counts cycles, so SCC members may need
merging or documented one-way declarations).
"""
import glob
import os
import re
import subprocess
import sys
from collections import defaultdict

WEAK_TYPES = set("WwVvUu")
AGG = "libskia"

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

def main():
    store = os.path.abspath(sys.argv[1])
    atoms_yaml = sys.argv[2]
    pkg_root = os.path.join(store, "pkg")
    fam = "skia--google"

    atoms = {}
    for d in sorted(glob.glob(os.path.join(pkg_root, "ports__" + fam + "__*"))):
        base = os.path.basename(d)
        m = re.match(r"^(.*)-\d[^-]*-[^-]+$", base[len("ports__" + fam + "__"):])
        atom = m.group(1) if m else base[len("ports__" + fam + "__"):]
        atoms[atom] = d

    defined_by, refs_by = {}, {}
    for atom, d in atoms.items():
        defined, undefined = {}, set()
        for lib in sorted(glob.glob(os.path.join(d, "lib", "*.a"))):
            dd, uu = nm_syms(lib)
            defined.update(dd)
            undefined |= uu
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

    # transitive reduction (derived is already "all reachable owners"; reduce)
    def reachable(a, graph, skip=None):
        seen, stack = set(), [a]
        while stack:
            u = stack.pop()
            for v in graph.get(u, ()):
                if v in seen or v == skip:
                    continue
                seen.add(v)
                stack.append(v)
        return seen

    direct = {}
    for a in derived:
        keep = set()
        for b in derived[a]:
            others = derived[a] - {b}
            if b not in reachable(a, {a: others, **{k: derived[k] for k in derived if k != a}}):
                keep.add(b)
        direct[a] = keep

    # SCCs (Tarjan-lite via iterative Kosaraju)
    nodes = sorted(set(atoms) | set(direct))
    adj = {n: sorted(direct.get(n, ())) for n in nodes}
    radj = defaultdict(list)
    for u, vs in adj.items():
        for v in vs:
            radj[v].append(u)
    order, seen = [], set()
    for n in nodes:
        if n in seen:
            continue
        stack = [(n, 0)]
        while stack:
            u, i = stack[-1]
            if u not in seen:
                seen.add(u)
            if i < len(adj.get(u, ())):
                stack[-1] = (u, i + 1)
                v = adj[u][i]
                if v not in seen:
                    stack.append((v, 0))
            else:
                order.append(u)
                stack.pop()
    sccs, seen2 = [], set()
    for n in reversed(order):
        if n in seen2:
            continue
        comp, stack = [], [n]
        seen2.add(n)
        while stack:
            u = stack.pop()
            comp.append(u)
            for v in radj.get(u, ()):
                if v not in seen2:
                    seen2.add(v)
                    stack.append(v)
        sccs.append(sorted(comp))

    print(f"# atoms={len(atoms)} derived-edges={sum(len(v) for v in derived.values())} "
          f"direct-edges={sum(len(v) for v in direct.values())}")
    print("# SCCS (>1 = cycle):")
    for c in sccs:
        if len(c) > 1:
            print("#   CYCLE:", c)
    print("# single-atom sccs:", sum(1 for c in sccs if len(c) == 1))
    print("EDGES = {")
    for a in sorted(direct):
        print(f"    {a!r}: {sorted(direct[a])!r},")
    print("}")

if __name__ == "__main__":
    main()
