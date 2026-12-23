#!/usr/bin/env python3
"""Direct machine proof for the libatomic atomic split (runtime-library battle).

  python3 tools/verify/libatomic_split_proof.py <gccsrc> <work>

Compile the FULL x86_64 real construction: 10 base units (gload/gstore/gcas/
gexch/glfree + lock=config/posix/lock.c + init/fenv=config/x86/{init,fenv}.c
+ fence/flag) + 11 SIZEOBJ templates each at SIZES 1 2 4 8 16 (-DN=) plus the
16-byte IFUNC alternates _16_1_/_16_2_ (-DIFUNC_ALT -mcx16). One atom per
template - the size/IFUNC variants are modes (G6 doctrine).

Assemble -> libatomic.a -> C smoke over the exported __atomic_*_N API via
function pointers (defeats builtin folding, forces real calls through the
atom boundaries).
"""

import os
import re
import shutil
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_subpkg_split as G  # noqa: E402

P = G.PACKAGES["libatomic"]
BASE = {
    "gload": "gload.c", "gstore": "gstore.c", "gcas": "gcas.c", "gexch": "gexch.c",
    "glfree": "glfree.c", "lock": "config/posix/lock.c", "init": "config/x86/init.c",
    "fenv": "config/x86/fenv.c", "fence": "fence.c", "flag": "flag.c",
}
TPLS = ["load", "store", "cas", "exch", "fadd", "fsub", "fand", "fior", "fxor", "fnand", "tas"]
SIZES = (1, 2, 4, 8, 16)
IFUNC_SIZES = (16,)

CONFIG_BODY = """\
#ifndef GCPKG_SHIM_CONFIG_H
#define GCPKG_SHIM_CONFIG_H
#define STDC_HEADERS 1
#define HAVE_STDLIB_H 1
#define HAVE_STDIO_H 1
#define HAVE_STRING_H 1
#define HAVE_STRINGS_H 1
#define HAVE_MEMORY_H 1
#define HAVE_UNISTD_H 1
#define HAVE_STDINT_H 1
#define HAVE_INTTYPES_H 1
#define HAVE_LIMITS_H 1
#define HAVE_SYS_TYPES_H 1
#define HAVE_SYS_STAT_H 1
#define HAVE_TIME_H 1
#define HAVE_FCNTL_H 1
#define HAVE_HIDDEN_VISIBILITY 1
#define HAVE_DECL_BASENAME 1
#define HAVE_DECL_ABORT 1
#define HAVE_DECL_ASPRINTF 1
#define HAVE_DECL_ERRNO 1
#define HAVE_DECL_GETC_UNLOCKED 1
#define HAVE_DLFCN_H 1
#define HAVE_FENV_H 1
#define SIZEOF_SHORT 2
#define SIZEOF_INT 4
#define SIZEOF_LONG 8
#define SIZEOF_LONG_LONG 8
#define SIZEOF_VOID_P 8
#include <stdio.h>
#include <sys/types.h>
#include <sys/stat.h>
#include <stdlib.h>
#include <string.h>
#include <memory.h>
#include <strings.h>
#include <inttypes.h>
#include <stdint.h>
#include <unistd.h>
#include <limits.h>
#include <time.h>
#include <fcntl.h>
#endif
"""

SMOKE_C = r"""
#include <config.h>
#include <stdio.h>
#include <stdint.h>
#include <stdbool.h>

/* exported libatomic API (libatomic.map), called through function pointers
   to defeat compiler builtin folding and force real atom-boundary calls */
extern void __atomic_store_4 (void *, int, int);
extern int __atomic_load_4 (void *, int);
extern int __atomic_exchange_4 (void *, int, int);
extern bool __atomic_compare_exchange_4 (volatile void *, void *, unsigned int, bool, int, int);
extern int __atomic_fetch_add_4 (void *, int, int);
extern int __atomic_fetch_sub_4 (void *, int, int);
extern int __atomic_fetch_and_4 (void *, int, int);
extern int __atomic_fetch_or_4 (void *, int, int);
extern int __atomic_fetch_xor_4 (void *, int, int);
extern int __atomic_fetch_nand_4 (void *, int, int);
extern bool __atomic_test_and_set_1 (void *, int);
extern bool __atomic_is_lock_free (size_t, const void *);
extern void __atomic_thread_fence (int);
extern void __atomic_feraiseexcept (int);

int main (void)
{
  volatile int x = 0;
  void (*pstore4) (void *, int, int) = __atomic_store_4;
  int (*pload4) (void *, int) = __atomic_load_4;
  int (*pexch4) (void *, int, int) = __atomic_exchange_4;
  bool (*pcas4) (volatile void *, void *, unsigned int, bool, int, int) = __atomic_compare_exchange_4;
  int (*pfadd4) (void *, int, int) = __atomic_fetch_add_4;
  int (*pfsub4) (void *, int, int) = __atomic_fetch_sub_4;
  int (*pfand4) (void *, int, int) = __atomic_fetch_and_4;
  int (*pfor4) (void *, int, int) = __atomic_fetch_or_4;
  int (*pfxor4) (void *, int, int) = __atomic_fetch_xor_4;
  int (*pfnand4) (void *, int, int) = __atomic_fetch_nand_4;
  bool (*ptas1) (void *, int) = __atomic_test_and_set_1;
  bool (*pilf) (size_t, const void *) = __atomic_is_lock_free;
  void (*pfence) (int) = __atomic_thread_fence;
  void (*pferaise) (int) = __atomic_feraiseexcept;
  int expected, desired, old;
  char tasbyte = 0;
  int n = 0;

  pstore4 ((void *) &x, 42, __ATOMIC_SEQ_CST); n++;
  if (pload4 ((void *) &x, __ATOMIC_SEQ_CST) != 42) { fprintf (stderr, "load\\n"); return 1; } n++;
  old = pexch4 ((void *) &x, 7, __ATOMIC_SEQ_CST); n++;
  if (old != 42) { fprintf (stderr, "exch\\n"); return 1; } n++;
  expected = 7; desired = 99;
  if (!pcas4 (&x, &expected, (unsigned int) desired, false,
              __ATOMIC_SEQ_CST, __ATOMIC_SEQ_CST))
    { fprintf (stderr, "cas\\n"); return 1; } n++;
  if (pload4 ((void *) &x, __ATOMIC_SEQ_CST) != 99) { fprintf (stderr, "load2\\n"); return 1; } n++;
  old = pfadd4 ((void *) &x, 1, __ATOMIC_SEQ_CST); n++;
  if (old != 99) { fprintf (stderr, "fadd\\n"); return 1; } n++;
  old = pfsub4 ((void *) &x, 1, __ATOMIC_SEQ_CST); n++;
  if (old != 100) { fprintf (stderr, "fsub\\n"); return 1; } n++;
  old = pfand4 ((void *) &x, 0x0f, __ATOMIC_SEQ_CST); n++;
  old = pfor4 ((void *) &x, 0x100, __ATOMIC_SEQ_CST); n++;
  old = pfxor4 ((void *) &x, 0x100, __ATOMIC_SEQ_CST); n++;
  old = pfnand4 ((void *) &x, 0xff, __ATOMIC_SEQ_CST); n++;
  if (ptas1 ((void *) &tasbyte, __ATOMIC_SEQ_CST)) { fprintf (stderr, "tas1\\n"); return 1; } n++;
  if (!ptas1 ((void *) &tasbyte, __ATOMIC_SEQ_CST)) { fprintf (stderr, "tas2\\n"); return 1; } n++;
  if (!pilf (4, (void *) &x)) { fprintf (stderr, "lockfree\\n"); return 1; } n++;
  pfence (__ATOMIC_SEQ_CST); n++;
  pferaise (0); n++;

  printf ("LIBATOMIC SMOKE OK %d\\n", n);
  return 0;
}
"""


def run(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, **kw)


def gen_auto_config(groot_src, work):
    src = open(os.path.join(groot_src, "libatomic", "auto-config.h.in")).read()
    src = re.sub(r"#undef (\w+)", r"#define \1 1", src)
    # non-boolean substitutions (configure stand-ins)
    src = src.replace("#define IFUNC_RESOLVER_ARGS 1", "#define IFUNC_RESOLVER_ARGS void")
    src = src.replace("#define WORDS_BIGENDIAN 1", "#define WORDS_BIGENDIAN 0")
    src = src.replace("#define AC_APPLE_UNIVERSAL_BUILD 1", "/* AC_APPLE_UNIVERSAL_BUILD unset */")
    open(os.path.join(work, "auto-config.h"), "w").write(src)
    open(os.path.join(work, "config.h"), "w").write(CONFIG_BODY)


def main():
    groot_src, work = sys.argv[1], sys.argv[2]
    shutil.rmtree(work, ignore_errors=True)
    os.makedirs(work)
    gen_auto_config(groot_src, work)

    inc = [work,
           os.path.join(groot_src, "libatomic", "config", "x86"),
           os.path.join(groot_src, "libatomic"),
           os.path.join(groot_src, "gcc", "config", "i386")]

    base_flags = ["gcc", "-c", "-O1", "-std=gnu99", "-DHAVE_CONFIG_H"]
    unit_objs = {}
    nobj = 0
    for name, rel in BASE.items():
        adir = os.path.join(work, "a-" + name)
        os.makedirs(adir)
        obj = os.path.join(adir, rel.rsplit("/", 1)[-1].replace(".c", ".o"))
        cmd = base_flags + ["-I" + d for d in inc] + \
              [os.path.join(groot_src, "libatomic", rel), "-o", obj]
        r = run(cmd)
        if r.returncode != 0:
            print("FAIL compile", name, rel)
            print(r.stderr[:2000])
            return 1
        unit_objs[name] = [obj]
        nobj += 1
        print("unit", name, "(1 TU)")

    for t in TPLS:
        adir = os.path.join(work, "a-" + t)
        os.makedirs(adir)
        objs = []
        for n in SIZES:
            obj = os.path.join(adir, "%s_%d.o" % (t, n))
            cmd = base_flags + ["-DN=%d" % n] + ["-I" + d for d in inc] + \
                  [os.path.join(groot_src, "libatomic", "%s_n.c" % t), "-o", obj]
            r = run(cmd)
            if r.returncode != 0:
                print("FAIL compile", t, "N=%d" % n)
                print(r.stderr[:2000])
                return 1
            objs.append(obj)
            nobj += 1
        for n in IFUNC_SIZES:
            for alt in (1, 2):
                obj = os.path.join(adir, "%s_%d_%d.o" % (t, n, alt))
                cmd = base_flags + ["-DN=%d" % n, "-DIFUNC_ALT=%d" % alt, "-mcx16"] + \
                      ["-I" + d for d in inc] + \
                      [os.path.join(groot_src, "libatomic", "%s_n.c" % t), "-o", obj]
                r = run(cmd)
                if r.returncode != 0:
                    print("FAIL compile", t, "N=%d IFUNC_ALT=%d" % (n, alt))
                    print(r.stderr[:2000])
                    return 1
                objs.append(obj)
                nobj += 1
        unit_objs[t] = objs
        print("unit", t, "(1 TU, %d mode objects)" % len(objs))

    unit_arcs = {}
    for name, objs in unit_objs.items():
        arc = os.path.join(work, "libatomic-%s.a" % name)
        run(["ar", "rcs", arc] + objs)
        unit_arcs[name] = arc

    # thin assembly over the whole libatomic.la source set
    merge = os.path.join(work, "merge")
    os.makedirs(merge)
    flat = []
    idx = 0
    for name, _d, _dep, _t in P["units"]:
        sub = os.path.join(merge, "a%03d" % idx)
        os.makedirs(sub)
        run(["ar", "x", os.path.abspath(unit_arcs[name])], cwd=sub)
        for fn in sorted(os.listdir(sub)):
            if fn.endswith(".o"):
                dst = os.path.join(merge, "a%03d_%s" % (idx, fn))
                shutil.move(os.path.join(sub, fn), dst)
                flat.append(dst)
        idx += 1
    libatomic_a = os.path.join(work, "libatomic.a")
    run(["ar", "rcs", libatomic_a] + flat)
    print("assembled", libatomic_a, os.path.getsize(libatomic_a), "bytes,", len(flat), "objects")

    smoke = os.path.join(work, "smoke.c")
    open(smoke, "w").write(SMOKE_C)
    so = os.path.join(work, "smoke.o")
    cmd = ["gcc", "-O1", "-std=gnu99", "-DHAVE_CONFIG_H"] + ["-I" + d for d in inc] + \
          ["-c", smoke, "-o", so]
    r = run(cmd)
    if r.returncode != 0:
        print("FAIL compile smoke")
        print(r.stderr[:3000])
        return 1
    exe = os.path.join(work, "smoke")
    r = run(["gcc", "-o", exe, so, libatomic_a, "-lpthread"])
    if r.returncode != 0:
        print("FAIL link smoke")
        print(r.stderr[:3000])
        return 1
    r = run([exe], cwd=work)
    if r.returncode != 0 or "LIBATOMIC SMOKE OK" not in r.stdout:
        print("FAIL run smoke")
        print(r.stdout[-1500:], r.stderr[-1500:])
        return 1
    print("smoke:", r.stdout.strip().splitlines()[-1])
    print("PROOF OK: %d units (%d mode objects) compile, assemble, link and run"
          % (len(unit_arcs), nobj))
    return 0


if __name__ == "__main__":
    sys.exit(main())
