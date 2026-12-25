#!/usr/bin/env python3
"""flat_cluster.py — source-level include-graph clustering for the gcc flat root.

Reads the pending flat files (gcc/*.c,cc,h,def,opt,...) from the extracted
source tree, builds the local #include graph, computes SCCs (Tarjan), and
prints a subsystem breakdown (filename-prefix families merged with their SCC
evidence) to guide the G2/G5 atom assignment.

Usage: flat_cluster.py <gcc-src-dir>
"""
import os
import re
import sys
from collections import defaultdict

INC = re.compile(r'^\s*#\s*include\s+"([^"]+)"', re.M)


def collect(root):
    files = {}
    for f in sorted(os.listdir(root)):
        p = os.path.join(root, f)
        if os.path.isfile(p) and f.rsplit(".", 1)[-1] in ("c", "cc", "h", "def", "opt", "ld", "exp", "awk"):
            files[f] = open(p, errors="replace").read()
    return files


def build_edges(files):
    names = set(files)
    edges = defaultdict(set)
    for f, txt in files.items():
        for m in INC.finditer(txt):
            inc = m.group(1)
            base = inc.split("/")[-1]
            if base in names and base != f:
                edges[f].add(base)
    return edges


def tarjan(nodes, edges):
    index, low, onstack, stack = {}, {}, set(), []
    comps, counter = [], [0]

    def strong(v):
        index[v] = low[v] = counter[0]
        counter[0] += 1
        stack.append(v)
        onstack.add(v)
        for w in edges.get(v, ()):
            if w not in index:
                strong(w)
                low[v] = min(low[v], low[w])
            elif w in onstack:
                low[v] = min(low[v], index[w])
        if low[v] == index[v]:
            comp = []
            while True:
                w = stack.pop()
                onstack.discard(w)
                comp.append(w)
                if w == v:
                    break
            comps.append(sorted(comp))

    for v in sorted(nodes):
        if v not in index:
            strong(v)
    return comps


def prefix_family(f):
    stem = f.rsplit(".", 1)[0]
    for pfx in ("tree-ssa", "tree-vrp", "tree-switch", "tree-parloops", "tree-chrec",
                "gimple-fold", "gimple-iterator", "ipa-cp", "ipa-sra", "ipa-pure-const",
                "ipa-modref", "ipa-icf", "ipa-inline", "ipa-fnsummary", "ipa-devirt",
                "lra-", "ira", "loop2", "loop-", "optabs", "emit-rtl", "real", "wide-int",
                "sched", "reorg", "postreload", "gcse", "cse", "combine", "dce", "dse",
                "df-", "dbgcnt", "diagnostic", "graphite", "gimplify", "omp-", "sanopt",
                "asan", "tsan", "ubsan", "lsan", "hwasan", "cfgrtl", "cfganal", "cfgbuild",
                "cfgcleanup", "cfgexpand", "cfghooks", "cfgloop", "calls", "caller-save",
                "reload", "regrename", "stack", "toplev", "passes", "pass_manager",
                "print-", "read-", "value-", "var-tracking", "vtables", "except", "expr",
                "fold-const", "builtins", "dojump", "expmed", "stor-layout", "stringpool",
                "target-", "tm-", "tm.h", "defaults", "options", "opts", "params", "plugin",
                "predict", "profile", "profiler", "insn-", "rtl", "rtlanal", "rtx",
                "alias", "alloc-pool", "attribs", "auto-inc-dec", "bb-reorder", "bitmap",
                "bt-", "btfout", "bypass", "cfi", "collect2", "compare-elim", "context",
                "convert", "coroutine", "coverage", "cp-demangle", "cse", "ctfc", "dbgcnt",
                "debug", "dce", "ddg", "doc", "dominance", "domwalk", "dumpfile", "dwarf2",
                "edit-context", "emit-rtl", "errors", "et-forest", "except", "exits",
                "expr", "fibonacci", "file-find", "file-prefix-map", "finalize", "fix-header",
                "fold-const", "function", "fwprop", "gcc", "gc", "gcse", "gen", "generic-match",
                "ggc", "gimple", "graph", "graphite", "gtype", "hash", "hash-table",
                "haifa", "hashtab", "hooks", "host", "host-ieee", "hwint", "ifcvt",
                "init-regs", "internal-fn", "intl", "ira", "i386", "lambda", "langhooks",
                "lcm", "libfuncs", "lim-exit", "line-map", "linker", "lra", "lto", "lto-streamer",
                "macro", "make-relative-prefix", "mcf", "md5", "memmodel", "memory-block",
                "mini-expand", "minimal", "modulo-sched", "multilib", "obstack", "omp",
                "opt-functions", "optabs", "options", "opts", "output", "params", "pass",
                "passes", "phi", "plugin", "predict", "prefix", "pretty-print", "print",
                "profile", "problema", "profile", "recog", "reg-stack", "regcprop",
                "regrename", "regs", "reload", "reorg", "resource", "rtl-error", "rtl-ssa",
                "rtlanal", "rtlhooks", "run-rtl-passes", "sanitizer", "sancov", "sbitmap",
                "sched", "sel-sched", "selftest", "sese", "shrink-wrap", "simplify-rtx",
                "sort", "speculation", "splay-tree", "ssa", "ssa-iterators", "statistics",
                "stmt", "stor-layout", "store-motion", "streamer", "stringpool", "substring",
                "sym-exec", "symtab", "sync-builtins", "system", "target", "target-globals",
                "target-memory-model", "targets-def", "targhooks", "testsuite", "toplev",
                "trans-mem", "tree", "tree-cfg", "tree-cfgcleanup", "tree-chrec",
                "tree-complex", "tree-data-ref", "tree-dfa", "tree-dump", "tree-eh",
                "tree-if-conv", "tree-inline", "tree-into-ssa", "tree-iterator", "tree-loop",
                "tree-nested", "tree-nrv", "tree-object-size", "tree-outof-ssa", "tree-parloops",
                "tree-phinodes", "tree-predcom", "tree-pretty-print", "tree-profile",
                "tree-scalar-evolution", "tree-sink", "tree-ssa", "tree-switch-conversion",
                "tree-tailcall", "tree-threadupdate", "tree-vect", "tree-vrp", "tsan",
                "typeclass", "ubsan", "unique-opts", "value-prof", "value-range", "var-tracking",
                "varasm", "vax", "vms", "vtable", "warnings", "wide-int", "xcoff"):
        if stem.startswith(pfx.rstrip("-")):
            return pfx.rstrip("-")
    return stem.split("-")[0]


def main():
    root = sys.argv[1]
    files = collect(root)
    edges = build_edges(files)
    comps = tarjan(set(files), edges)
    multi = [c for c in comps if len(c) > 1]
    fam = defaultdict(list)
    for f in files:
        fam[prefix_family(f)].append(f)
    print(f"flat files: {len(files)}  include-edges: {sum(len(v) for v in edges.values())}  SCCs>1: {len(multi)}")
    print("\n== SCCs (mutual-include clusters) ==")
    for c in sorted(multi, key=len, reverse=True)[:25]:
        print(f"  [{len(c)}] {' '.join(c[:12])}{' ...' if len(c) > 12 else ''}")
    print("\n== prefix families ==")
    for k in sorted(fam, key=lambda k: -len(fam[k])):
        print(f"  {len(fam[k]):4d}  {k}")


if __name__ == "__main__":
    main()
