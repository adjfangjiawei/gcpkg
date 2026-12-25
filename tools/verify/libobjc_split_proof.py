#!/usr/bin/env python3
"""Direct machine proof for the libobjc atomic split (runtime-library battle).

  python3 tools/verify/libobjc_split_proof.py <gccsrc> <work>

Compile the 16 oracle-clean C TUs -> per-unit .a -> thin assembly libobjc.a ->
C runtime smoke (hash tables, sarray dispatch arrays, nil stub, allocator,
error failure path in a forked child) with documented boundary stand-ins
for the 8 compile-deferred TUs (tm.h chain / runtime-info.h / cc1obj).

Boundary TU cluster (same doctrine as genoptions/genconditions): encoding/
sendmsg/thr reach the generated tm.h chain + runtime-info.h (cc1obj query);
the 5 .m files need the ObjC frontend cc1obj. Their link symbols are provided
by the smoke as explicitly documented stand-ins.
"""

import os
import shutil
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_subpkg_split as G  # noqa: E402

P = G.PACKAGES["libobjc"]
BOUNDARY = {"NXConstStr", "Object", "Protocol", "accessors", "linking",
            "encoding", "sendmsg", "thr"}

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

SMOKE_C = r"""
#include <config.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/wait.h>
#include "objc/objc.h"
#include "objc/runtime.h"
#include "objc/thr.h"
#include "objc-private/common.h"
#include "objc-private/error.h"
#include "objc-private/hash.h"
#include "objc-private/sarray.h"

/* ---- boundary stand-ins (compile-deferred TUs: thr/sendmsg/encoding +
   accessors.m/linking.m need cc1obj or the generated tm.h chain) ---- */
objc_mutex_t objc_mutex_allocate (void) { static int d; return (objc_mutex_t) &d; }
int objc_mutex_deallocate (objc_mutex_t m) { (void) m; return 0; }
int objc_mutex_lock (objc_mutex_t m) { (void) m; return 0; }
int objc_mutex_unlock (objc_mutex_t m) { (void) m; return 0; }
int objc_mutex_trylock (objc_mutex_t m) { (void) m; return 0; }
int __objc_init_thread_system (void) { return 0; }
void __objc_init_dispatch_tables (void) {}
void __objc_install_premature_dtable (Class c) { (void) c; }
void __objc_update_dispatch_table_for_class (Class c) { (void) c; }
void __objc_accessors_init (void) {}
void __objc_linking (void) {}
struct objc_method *search_for_method_in_list (struct objc_method_list *l, SEL m)
{ (void) l; (void) m; return 0; }
void class_add_method_list (Class c, struct objc_method_list *l) { (void) c; (void) l; }
const char *objc_skip_type_qualifiers (const char *t) { return t; }
struct sarray *__objc_uninstalled_dtable = 0;

/* force-link anchors for the clean units' entry faces */
extern void nil_method (void);
extern void *objc_malloc (size_t);
extern void objc_free (void *);

static unsigned int hf (void *p, const void *k) { (void) p; return (unsigned int) (((uintptr_t) k) & 3); }
static int cf (const void *a, const void *b) { return a == b; }

static int dies (void (*fn) (void))
{
  pid_t p = fork ();
  if (p == 0) { fn (); _exit (0); }
  int st = 0;
  waitpid (p, &st, 0);
  return WIFSIGNALED (st) || (WIFEXITED (st) && WEXITSTATUS (st) != 0);
}

static void fail_fn (void) { _objc_abort ("libobjc smoke failure path\n"); }

int main (void)
{
  void *anchor = (void *) nil_method;

  /* hash unit runtime: table round-trip */
  cache_ptr h = objc_hash_new (4, hf, cf);
  if (!h) { fprintf (stderr, "hash_new\n"); return 1; }
  int k1 = 1, k2 = 2, v1 = 11, v2 = 22;
  objc_hash_add (&h, &k1, &v1);
  objc_hash_add (&h, &k2, &v2);
  if (objc_hash_value_for_key (h, &k1) != &v1) { fprintf (stderr, "hash_find\n"); return 1; }
  objc_hash_delete (h);

  /* sarray unit runtime: dispatch-array round-trip */
  int dflt = 7;
  struct sarray *sa = sarray_new (2, &dflt);
  if (!sa) { fprintf (stderr, "sarray_new\n"); return 1; }
  int x = 99;
  /* sidx is a bitfield-packed index (PRECOMPUTE_SELECTORS): encode offsets */
  sarray_at_put (sa, soffset_encode (1), &x);
  if (sarray_get (sa, soffset_encode (1)) != &x) { fprintf (stderr, "sarray_get\n"); return 1; }
  if (sarray_get (sa, soffset_encode (0)) != &dflt) { fprintf (stderr, "sarray_default\n"); return 1; }
  sarray_free (sa);

  /* memory unit runtime: allocator wrappers */
  void *p = objc_malloc (128);
  if (!p) { fprintf (stderr, "xmalloc\n"); return 1; }
  memset (p, 0x5a, 128);
  objc_free (p);

  /* error unit runtime: failure path in a forked child (death = success) */
  if (!dies (fail_fn)) { fprintf (stderr, "_objc_abort did not die\n"); return 1; }

  if (anchor == NULL) return 1;
  printf ("LIBOBJC SMOKE OK\n");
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
    open(os.path.join(work, "tconfig.h"), "w").write(CONFIG_BODY)  # target-config stand-in

    inc = [work,
           os.path.join(groot_src, "include"),
           os.path.join(groot_src, "libobjc"),
           os.path.join(groot_src, "libgcc"),
           os.path.join(groot_src, "gcc")]

    unit_arcs = {}
    ntu = 0
    for name, _desc, _deps, tus in P["units"]:
        if name in BOUNDARY:
            print("boundary unit", name, "catalogued, compile-deferred")
            continue
        adir = os.path.join(work, "a-" + name)
        os.makedirs(adir)
        objs = []
        for tu in tus:
            src = os.path.join(groot_src, "libobjc", tu)
            obj = os.path.join(adir, tu.rsplit(".", 1)[0] + ".o")
            cmd = ["gcc", "-c", "-O1", "-std=gnu99", "-DHAVE_CONFIG_H",
                   "-DUSED_FOR_TARGET"]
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
        arc = os.path.join(work, "libobjc-%s.a" % name)
        run(["ar", "rcs", arc] + objs)
        unit_arcs[name] = arc
        print("unit", name, "(%d TU)" % len(tus))

    # thin assembly over the proven set
    merge = os.path.join(work, "merge")
    os.makedirs(merge)
    flat = []
    idx = 0
    for name, _d, _dep, _t in P["units"]:
        if name not in unit_arcs:
            continue
        sub = os.path.join(merge, "a%03d" % idx)
        os.makedirs(sub)
        run(["ar", "x", os.path.abspath(unit_arcs[name])], cwd=sub)
        for fn in sorted(os.listdir(sub)):
            if fn.endswith(".o"):
                dst = os.path.join(merge, "a%03d_%s" % (idx, fn))
                shutil.move(os.path.join(sub, fn), dst)
                flat.append(dst)
        idx += 1
    libobjc_a = os.path.join(work, "libobjc.a")
    run(["ar", "rcs", libobjc_a] + flat)
    print("assembled", libobjc_a, os.path.getsize(libobjc_a), "bytes,", len(flat), "objects")

    smoke = os.path.join(work, "smoke.c")
    open(smoke, "w").write(SMOKE_C)
    so = os.path.join(work, "smoke.o")
    cmd = ["gcc", "-O1", "-std=gnu99", "-DHAVE_CONFIG_H", "-DUSED_FOR_TARGET"]
    for d in inc:
        cmd += ["-I", d]
    cmd += ["-c", smoke, "-o", so]
    r = run(cmd)
    if r.returncode != 0:
        print("FAIL compile smoke")
        print(r.stderr[:3000])
        return 1
    exe = os.path.join(work, "smoke")
    r = run(["gcc", "-o", exe, so, libobjc_a])
    if r.returncode != 0:
        print("FAIL link smoke")
        print(r.stderr[:3000])
        return 1
    r = run([exe], cwd=work)
    if r.returncode != 0 or "LIBOBJC SMOKE OK" not in r.stdout:
        print("FAIL run smoke")
        print(r.stdout[-1500:], r.stderr[-1500:])
        return 1
    print("smoke:", r.stdout.strip().splitlines()[-1])
    print("PROOF OK: %d clean units (%d TUs) compile, assemble, link and run; "
          "8 boundary TUs catalogued (compile-deferred)" % (len(unit_arcs), ntu))
    return 0


if __name__ == "__main__":
    sys.exit(main())
