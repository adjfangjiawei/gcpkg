#!/usr/bin/env python3
"""Direct machine proof for the libvtv atomic split (runtime-library battle).

  python3 tools/verify/libvtv_split_proof.py <gccsrc> <work>

Compile 5 units (start/malloc/rts/utils/end) -> per-unit .a -> thin assembly
libvtv.a -> C++ runtime smoke: allocator round-trip, failure-log write,
register/verify vtable-pointer round-trip, the verification-failure abort
path in a forked child (death = success), and the section markers force-linked.
vtv_start.c/vtv_end.c compile from their real home (libgcc/, symlinked at
build). vtv_fail.cc ships in tree but is NOT part of the manifest (its
vtv_fail lives in vtv_rts.cc).
"""

import os
import shutil
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_subpkg_split as G  # noqa: E402
import gen_libiberty_split as GI  # noqa: E402

P = G.PACKAGES["libvtv"]
SYMLINKED = {"vtv_start.c": "libgcc/vtv_start.c", "vtv_end.c": "libgcc/vtv_end.c"}

CONFIG_BODY = """\
#ifndef GCPKG_SHIM_CONFIG_H
#define GCPKG_SHIM_CONFIG_H
#define STDC_HEADERS 1
#define HAVE_ALLOCA 1
#define HAVE_ALLOCA_H 1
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

SMOKE_CXX = r"""
#include <config.h>
#include <cstdlib>
#include <cstdio>
#include <cstring>
#include <unistd.h>
#include <sys/wait.h>
#include "vtv_rts.h"
#include "vtv_malloc.h"

extern "C" {
  extern char _vtable_map_vars_start;
  extern char _vtable_map_vars_end;
  extern void __VLTunprotect (void);
  extern void __VLTprotect (void);
}
/* C++ linkage (their definitions are mangled C++) */
extern int __vtv_open_log (const char *);
extern void __vtv_add_to_log (int, const char *, ...);
extern void __vtv_log_verification_failure (const char *, bool);
extern void __vtv_verify_fail (void **, const void *);

static int dies (void (*fn) (void **, const void *), void **s, const void *v)
{
  pid_t p = fork ();
  if (p == 0)
    {
      fn (s, v);
      _exit (0);
    }
  int st = 0;
  waitpid (p, &st, 0);
  return WIFSIGNALED (st) || (WIFEXITED (st) && WEXITSTATUS (st) != 0);
}

int main ()
{
  void *anchors[2] = { &_vtable_map_vars_start, &_vtable_map_vars_end };

  // vtable_map_vars protection windows: startup runs the constructor(98)
  // __VLTunprotect + constructor(100) __VLTprotect pair (libgcc/vtv_start.c /
  // vtv_end.c), leaving .vtable_map_vars READ-ONLY. All runtime writes to the
  // protected vars (obstack arena metadata, registration maps) happen inside
  // explicit unprotect/protect brackets - the embedder contract.
  __VLTunprotect ();

  // malloc unit runtime: arena allocator round-trip
  __vtv_malloc_init ();
  void *p = __vtv_malloc (256);
  if (p == NULL) { fprintf (stderr, "vtv_malloc NULL\n"); return 1; }
  memset (p, 0xa5, 256);
  __vtv_free (p);
  size_t pages = (size_t) __vtv_count_mmapped_pages ();
  fprintf (stderr, "mmapped pages: %zu\n", pages);

  // utils unit runtime: failure log (VTV_LOGS_DIR-backed; returns the log fd)
  setenv ("VTV_LOGS_DIR", ".", 1);
  int lfd = __vtv_open_log ("smoke.log");
  if (lfd < 0) { fprintf (stderr, "open_log %d\n", lfd); return 1; }
  __vtv_add_to_log (lfd, "vtv smoke %d\n", 42);
  __vtv_log_verification_failure ("vtv smoke", false);

  // rts unit runtime: register/verify round-trip over a vtable slot
  // (__VLTRegisterPair(set_handle_ptr, set_symbol_key, size_hint, vtable_ptr))
  char vtbl[16];
  static char set_key;
  void *slot = NULL;
  __VLTRegisterPair (&slot, &set_key, 0, vtbl);
  const void *ok = __VLTVerifyVtablePointer (&slot, vtbl);
  if (ok != (const void *) vtbl) { fprintf (stderr, "verify %p\n", ok); return 1; }

  // verification-failure abort path in a forked child (death = success)
  fprintf (stderr, "step fork\n");
  if (!dies (__vtv_verify_fail, &slot, vtbl + 8))
    { fprintf (stderr, "verify_fail did not die\n"); return 1; }
  fprintf (stderr, "step fork ok\n");

  // start/end unit runtime: close the protection window (RO again)
  __VLTprotect ();
  fprintf (stderr, "step protect ok\n");

  if (anchors[0] == NULL || anchors[1] == NULL) return 1;
  printf ("LIBVTV SMOKE OK\n");
  return 0;
}
"""


def run(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, **kw)


def main():
    groot_src, work = sys.argv[1], sys.argv[2]
    shutil.rmtree(work, ignore_errors=True)
    os.makedirs(work)
    open(os.path.join(work, "config.h"), "w").write(CONFIG_BODY)

    inc = [work,
           os.path.join(groot_src, "include"),
           os.path.join(groot_src, "libvtv")]

    unit_arcs = {}
    ntu = 0
    for name, _desc, _deps, tus in P["units"]:
        adir = os.path.join(work, "a-" + name)
        os.makedirs(adir)
        objs = []
        for tu in tus:
            rel = SYMLINKED.get(tu, "libvtv/" + tu)
            src = os.path.join(groot_src, rel)
            obj = os.path.join(adir, tu.rsplit(".", 1)[0] + ".o")
            lang = ["-std=gnu++17"] if tu.endswith(".cc") else ["-std=gnu99"]
            cmd = ["g++" if tu.endswith(".cc") else "gcc", "-c", "-O1"] + lang + \
                  ["-DHAVE_CONFIG_H"]
            for d in inc:
                cmd += ["-I", d]
            cmd += [src, "-o", obj]
            r = run(cmd)
            if r.returncode != 0:
                print("FAIL compile", name, tu)
                print(r.stderr[:2500])
                return 1
            objs.append(obj)
            ntu += 1
        arc = os.path.join(work, "libvtv-%s.a" % name)
        run(["ar", "rcs", arc] + objs)
        unit_arcs[name] = arc
        print("unit", name, "(%d TU)" % len(tus))

    # thin assembly over the libvtv.la source set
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
    libvtv_a = os.path.join(work, "libvtv.a")
    run(["ar", "rcs", libvtv_a] + flat)
    print("assembled", libvtv_a, os.path.getsize(libvtv_a), "bytes,", len(flat), "objects")

    # libiberty cross closure (vtv-malloc -> obstack)
    need = set()
    for vals in P.get("external", {}).values():
        for v in vals:
            if "/" not in v:
                need.add(v)
    changed = True
    gi_deps = {n: set(deps) for n, _d, deps in GI.UNITS}
    while changed:
        changed = False
        for n in list(need):
            for d in gi_deps.get(n, ()):
                if d not in need:
                    need.add(d)
                    changed = True
    ib_objs = []
    ib_dir = os.path.join(work, "iberty")
    os.makedirs(ib_dir)
    for n in sorted(need):
        for tu in GI.unit_tus(n):
            src = os.path.join(groot_src, "libiberty", tu)
            obj = os.path.join(ib_dir, n + "_" + tu.replace(".c", ".o"))
            cmd = ["gcc", "-c", "-O1", "-std=gnu99", "-DHAVE_CONFIG_H",
                   "-I", work, "-I", os.path.join(groot_src, "include")]
            cmd += [src, "-o", obj]
            r = run(cmd)
            if r.returncode != 0:
                print("FAIL compile libiberty", n, tu)
                print(r.stderr[:1500])
                return 1
            ib_objs.append(obj)
    iberty_a = os.path.join(work, "libiberty-support.a")
    run(["ar", "rcs", iberty_a] + ib_objs)
    print("libiberty closure: %d units, %d objects" % (len(need), len(ib_objs)))

    smoke = os.path.join(work, "smoke.cc")
    open(smoke, "w").write(SMOKE_CXX)
    so = os.path.join(work, "smoke.o")
    cmd = ["g++", "-O1", "-std=gnu++17", "-DHAVE_CONFIG_H"]
    for d in inc:
        cmd += ["-I", d]
    cmd += ["-c", smoke, "-o", so]
    r = run(cmd)
    if r.returncode != 0:
        print("FAIL compile smoke")
        print(r.stderr[:3000])
        return 1
    exe = os.path.join(work, "smoke")
    r = run(["g++", "-o", exe, so, libvtv_a, iberty_a, "-lpthread", "-ldl"])
    if r.returncode != 0:
        print("FAIL link smoke")
        print(r.stderr[:3000])
        return 1
    r = run([exe], cwd=work)
    if r.returncode != 0 or "LIBVTV SMOKE OK" not in r.stdout:
        print("FAIL run smoke")
        print(r.stdout[-1500:], r.stderr[-1500:])
        return 1
    print("smoke:", r.stdout.strip().splitlines()[-1])
    print("PROOF OK: %d units (%d TUs) compile, assemble, link and run" % (len(unit_arcs), ntu))
    return 0


if __name__ == "__main__":
    sys.exit(main())
