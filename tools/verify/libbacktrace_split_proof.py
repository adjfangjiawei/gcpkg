#!/usr/bin/env python3
"""Direct compile proof for the §7.0.4 libbacktrace split (no gcpkg needed).

Applies the emitted anchored patches exactly like plugins/recipe/atomic.lua
patch_file_anchors (literal find/replace, min=max=1), compiles one TU variant
per cluster with host gcc, then links every TU of the family and checks the
symbol table (nm) for cross-cluster resolution.

Usage: python3 tools/verify/libbacktrace_split_proof.py <srcdir> <patchdir> <workdir>
"""
import os
import re
import shutil
import subprocess
import sys

SMOKE_C = """#include \"backtrace.h\"
#include <stdio.h>
static void err(void *d, const char *msg, int e) { (void)d; fprintf(stderr, \"err: %s (%d)\\n\", msg, e); }
static int full_cb(void *d, uintptr_t pc, const char *fn, int line, const char *file, int disc) {
  (void)d; (void)disc;
  printf(\"%p %s %s:%d\\n\", (void *)pc, fn ? fn : \"?\", file ? file : \"?\", line);
  return 0;
}
static void syminfo_cb(void *d, uintptr_t pc, const char *sym, uintptr_t val, uintptr_t sz) {
  (void)d; (void)val; (void)sz;
  printf(\"sym %p %s\\n\", (void *)pc, sym ? sym : \"?\");
}
int main(int argc, char **argv) {
  (void)argc;
  struct backtrace_state *st = backtrace_create_state(argv[0], 1, err, NULL);
  if (!st) { fprintf(stderr, \"create_state failed\\n\"); return 1; }
  backtrace_full(st, 0, full_cb, err, NULL);
  backtrace_syminfo(st, (uintptr_t)&main, syminfo_cb, err, NULL);
  printf(\"SMOKE OK\\n\");
  return 0;
}
"""

CLUSTERS = {
    "dwarf.yaml": ["dwarf-buf", "dwarf-attr", "dwarf-index", "dwarf-lines", "dwarf-abbrev",
                   "dwarf-ranges", "dwarf-function", "dwarf-lookup"],
    "elf.yaml": ["elf-io", "elf-crc", "elf-syms", "elf-debuglink", "elf-zlib", "elf-zstd",
                 "elf-lzma", "elf-uncompress", "elf-file"],
}
MACRO = {"dwarf.yaml": "LBT_DWARF", "elf.yaml": "LBT_ELF"}

# Linux default TU set (upstream Makefile.am: one alternative per group)
PLAIN_TUS = ["state.c", "alloc.c", "atomic.c", "read.c", "posix.c", "sort.c", "simple.c",
             "print.c", "fileline.c", "backtrace.c"]
# mutually exclusive alternatives (compiled+archived, never co-linked)
ALT_TUS = ["mmap.c", "instrumented_alloc.c", "mmapio.c", "nounwind.c",
           "macho.c", "pecoff.c", "xcoff.c", "unknown.c"]


def load_rules(path):
    """Minimal YAML reader for our emitted doc (schema 1)."""
    text = open(path).read()
    rules = []
    cur = None
    mode = None
    for ln in text.splitlines():
        if ln.startswith("  - desc:"):
            cur = {"desc": ln.split("desc:", 1)[1].strip().strip('"')}
            rules.append(cur)
        elif ln.startswith("    find: |-"):
            mode = "find"; cur["find"] = []
        elif ln.startswith("    replace: |-"):
            mode = "replace"; cur["replace"] = []
        elif ln.startswith("    min_matches:"):
            mode = None
        elif mode and ln.startswith("      "):
            cur[mode].append(ln[6:])
    for r in rules:
        r["find"] = "\n".join(r["find"])
        r["replace"] = "\n".join(r["replace"])
    return rules


def apply_rules(text, rules, tag):
    for r in rules:
        n = text.count(r["find"])
        assert n == 1, "%s: rule '%s' matched %d (want 1)" % (tag, r["desc"], n)
        text = text.replace(r["find"], r["replace"], 1)
    return text


def main():
    srcdir, patchdir, work = sys.argv[1], sys.argv[2], sys.argv[3]
    shutil.rmtree(work, ignore_errors=True)
    os.makedirs(work)
    cfg = """#ifndef LBT_PROOF_CONFIG_H
#define LBT_PROOF_CONFIG_H
#define _GNU_SOURCE 1
#define BACKTRACE_ELF_SIZE 64
#define BACKTRACE_XCOFF_SIZE 32
#define HAVE_ATOMIC_FUNCTIONS 1
#define HAVE_SYNC_FUNCTIONS 1
#define HAVE_CLOCK_GETTIME 1
#define HAVE_DECL_GETPAGESIZE 1
#define HAVE_DECL_STRNLEN 1
#define HAVE_DLFCN_H 1
#define HAVE_DL_ITERATE_PHDR 1
#define HAVE_FCNTL 1
#define HAVE_INTTYPES_H 1
#define HAVE_LINK_H 1
#define HAVE_LSTAT 1
#define HAVE_MEMORY_H 1
#define HAVE_READLINK 1
#define HAVE_STDINT_H 1
#define HAVE_STDLIB_H 1
#define HAVE_STRINGS_H 1
#define HAVE_STRING_H 1
#define HAVE_SYS_MMAN_H 1
#define HAVE_SYS_STAT_H 1
#define HAVE_SYS_TYPES_H 1
#define HAVE_UNISTD_H 1
#define STDC_HEADERS 1
#define SIZEOF_VOID_P 8
#endif
"""
    open(os.path.join(work, "config.h"), "w").write(cfg)

    objs = []
    for doc, clusters in CLUSTERS.items():
        src = doc.replace(".yaml", ".c")
        rules = load_rules(os.path.join(patchdir, doc))
        text = open(os.path.join(srcdir, src)).read()
        patched = apply_rules(text, rules, doc)
        pp = os.path.join(work, "patched_" + src)
        open(pp, "w").write(patched)
        for c in clusters:
            macro = "%s_%s" % (MACRO[doc], c.upper().replace("-", "_"))
            o = os.path.join(work, c + ".o")
            cmd = ["gcc", "-c", "-O2", "-std=gnu99", "-D" + macro,
                   "-I", work, "-I", work, "-I", srcdir, pp, "-o", o]
            # upstream needs config.h; synthesize a Linux one
            r = subprocess.run(cmd, capture_output=True, text=True)
            if r.returncode != 0:
                print("FAIL compile", c)
                print(r.stderr[:3000])
                return 1
            objs.append(o)
            print("compiled", c)

    for tu in PLAIN_TUS + ALT_TUS:
        p = os.path.join(srcdir, tu)
        if not os.path.isfile(p):
            continue
        o = os.path.join(work, tu.replace(".c", ".o"))
        r = subprocess.run(["gcc", "-c", "-O2", "-std=gnu99", "-I", work, "-I", work, "-I", srcdir, p, "-o", o],
                           capture_output=True, text=True)
        if r.returncode != 0:
            print("FAIL compile", tu)
            print(r.stderr[:3000])
            return 1
        objs.append(o)
        print("compiled", tu)

    # link archive = Linux default set only (alternatives stay out of the link)
    core = [o for o in objs if not any(a.replace(".c", ".o") in o for a in ALT_TUS)]
    arc = os.path.join(work, "libbacktrace.a")
    subprocess.run(["ar", "rcs", arc] + core, check=True)
    print("archived", arc, os.path.getsize(arc), "bytes")

    smoke = os.path.join(work, "smoke.c")
    open(smoke, "w").write(SMOKE_C)
    so = os.path.join(work, "smoke.o")
    subprocess.run(["gcc", "-O1", "-g", "-std=gnu99", "-I", srcdir, "-I", work,
                    "-c", smoke, "-o", so], check=True)
    exe = os.path.join(work, "smoke")
    r = subprocess.run(["gcc", "-o", exe, so, "-Wl,--whole-archive", arc,
                        "-Wl,--no-whole-archive", "-ldl"], capture_output=True, text=True)
    if r.returncode != 0:
        print("FAIL link smoke")
        print(r.stderr[:3000])
        return 1
    r = subprocess.run([exe], capture_output=True, text=True)
    if r.returncode != 0 or "SMOKE OK" not in r.stdout:
        print("FAIL run smoke")
        print(r.stdout[-2000:], r.stderr[-2000:])
        return 1
    for ln in r.stdout.splitlines():
        print("smoke:", ln)

    r = subprocess.run(["nm", "--undefined-only", arc], capture_output=True, text=True)
    undef = sorted(set(l.split()[-1] for l in r.stdout.splitlines() if l.strip()))
    known = set()
    r2 = subprocess.run(["nm", "--defined-only", arc], capture_output=True, text=True)
    for l in r2.stdout.splitlines():
        parts = l.split()
        if len(parts) >= 3:
            known.add(parts[-1])
    extern_ok = set("""abort close dl_iterate_phdr fcntl fprintf fputc free fstat getpid
        lseek lstat malloc memcmp memcpy memset mmap munmap open read readlink realloc
        snprintf stderr strcmp strdup strerror strlen strncmp strncpy strnlen strrchr strtol
        _Unwind_Backtrace _Unwind_GetIP _GLOBAL_OFFSET_TABLE_""".split())
    missing = [u for u in undef if u not in known and not u.startswith("__")
               and u not in extern_ok and not u.endswith(".o:")]
    print("undefined:", len(undef), "archive-internal resolved:", len(undef) - len(missing))
    if missing:
        print("UNRESOLVED:", missing)
        return 1
    print("PROOF OK: clusters compile, link (--whole-archive) and run (see smoke above)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
