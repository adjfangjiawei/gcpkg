#!/usr/bin/env python3
"""Direct machine proof for the libitm transactional-memory split (runtime-library battle).

  python3 tools/verify/libitm_split_proof.py <gccsrc> <work>

Compile the FULL x86_64 real construction: 22 TUs = 16 top-level .cc +
config/linux/rwlock.cc + config/generic/tls.cc + config/x86/{x86_sse.cc(-msse),
x86_avx.cc(-mavx),sjlj.S} + config/linux/futex.cc. Flags = the Makefile.am
AM_CXXFLAGS (-std=gnu++0x -funwind-tables -fno-exceptions -fno-rtti
-fabi-version=4) plus HAVE_AS_AVX config define.

Assemble -> libitm.a -> C++ smoke: real GNU TM transactions (-fgnu-tm)
plus direct _ITM_* API calls (begin/commit/malloc/free/getTransactionId)
through the atom boundaries.
"""

import os
import shutil
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_subpkg_split as G  # noqa: E402

P = G.PACKAGES["libitm"]

CONFIG_BODY = """\
#ifndef GCPKG_SHIM_CONFIG_H
#define GCPKG_SHIM_CONFIG_H
#define STDC_HEADERS 1
#define HAVE_STDLIB_H 1
#define HAVE_STRING_H 1
#define HAVE_STDIO_H 1
#define HAVE_UNISTD_H 1
#define HAVE_STDINT_H 1
#define HAVE_INTTYPES_H 1
#define HAVE_PTHREAD_H 1
#define HAVE_FUTEX 1
#define HAVE_ARCH_FUTEX 1
#define HAVE_AS_AVX 1
#define HAVE_ATTRIBUTE_VISIBILITY 1
#define HAVE_HIDDEN_VISIBILITY 1
#define HAVE_ALIAS_ATTRIBUTE 1
#define HAVE_GETLINE 1
#define HAVE_GETPID 1
#define HAVE_STRERROR 1
#define HAVE_MEMALIGN 1
#define HAVE_POSIX_MEMALIGN 1
#define HAVE_MALLINFO 1
#define HAVE_SYSCONF 1
#define HAVE_STRNCMP 1
#define HAVE_PROCESS_SHARED_FUTEX 1
#define HAVE_AS_FTS 1
#define HAVE_IFUNC 1
#define SIZEOF_SHORT 2
#define SIZEOF_INT 4
#define SIZEOF_LONG 8
#define SIZEOF_LONG_LONG 8
#define SIZEOF_VOID_P 8
#endif
"""

SMOKE_CC = r"""
#include <config.h>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cstdint>

extern "C" {
extern uint32_t _ITM_beginTransaction (uint32_t, ...);
extern void _ITM_commitTransaction (void);
extern void *_ITM_malloc (size_t);
extern void _ITM_free (void *);
extern uint32_t _ITM_getTransactionId (void);
extern void _ITM_abortTransaction (void) __attribute__((noreturn));
}

static int plain = 0;
static int observed = 0;

int main (void)
{
  int n = 0;
  int *p;
  uint32_t tid;

  /* real GNU TM transactions through the dispatch (beginend + methods) */
  __transaction_atomic { plain = plain + 41; } n++;
  __transaction_atomic { plain += 1; } n++;
  if (plain != 42) { fprintf (stderr, "tm add: %d\n", plain); return 1; } n++;

  __transaction_atomic { observed = plain * 2; } n++;
  if (observed != 84) { fprintf (stderr, "tm observed: %d\n", observed); return 1; } n++;

  /* read-set / write-set across a block with a pointer */
  p = (int *) _ITM_malloc (sizeof (int)); n++;
  if (!p) { fprintf (stderr, "itm malloc\n"); return 1; } n++;
  __transaction_atomic { *p = 1234; plain = plain + *p; } n++;
  if (plain != 1276) { fprintf (stderr, "tm ptr: %d\n", plain); return 1; } n++;
  _ITM_free (p); n++;

  /* direct API: explicit begin/commit cycle */
  _ITM_beginTransaction (0); n++;
  plain += 100; n++;
  _ITM_commitTransaction (); n++;
  if (plain != 1376) { fprintf (stderr, "direct begin/commit: %d\n", plain); return 1; } n++;

  tid = _ITM_getTransactionId (); n++;
  if (tid == 0) { fprintf (stderr, "tid\n"); return 1; } n++;

  printf ("LIBITM SMOKE OK %d\n", n);
  return 0;
}
"""


def run(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, **kw)


def main():
    groot_src, work = sys.argv[1], sys.argv[2]
    shutil.rmtree(work, ignore_errors=True)
    os.makedirs(work)
    groot = os.path.join(groot_src, "libitm")
    open(os.path.join(work, "config.h"), "w").write(CONFIG_BODY)

    inc = [work,
           os.path.join(groot, "config", "linux", "x86"),
           os.path.join(groot, "config", "linux"),
           os.path.join(groot, "config", "x86"),
           os.path.join(groot, "config", "posix"),
           os.path.join(groot, "config", "generic"),
           groot]

    cxxflags = ["-c", "-O1", "-std=gnu++0x", "-funwind-tables", "-fno-exceptions",
                "-fno-rtti", "-fabi-version=4"]

    unit_objs = {}
    for name, _desc, _dep, tus in P["units"]:
        tu = tus[0]
        adir = os.path.join(work, "a-" + name)
        os.makedirs(adir)
        obj = os.path.join(adir, tu.rsplit("/", 1)[-1].replace(".cc", "").replace(".S", "") + ".o")
        src = os.path.join(groot, tu)
        if tu.endswith(".S"):
            cmd = ["gcc", "-c", "-O1"] + ["-I" + d for d in inc] + [src, "-o", obj]
        else:
            extra = []
            if tu.endswith("x86_sse.cc"):
                extra = ["-msse"]
            elif tu.endswith("x86_avx.cc"):
                extra = ["-mavx"]
            cmd = ["g++"] + cxxflags + extra + ["-I" + d for d in inc] + [src, "-o", obj]
        r = run(cmd)
        if r.returncode != 0:
            print("FAIL compile", name, tu)
            print(r.stderr[:2000])
            return 1
        unit_objs[name] = obj
        print("unit", name, "(", tu, ")")

    unit_arcs = {}
    for name, obj in unit_objs.items():
        arc = os.path.join(work, "libitm-%s.a" % name)
        run(["ar", "rcs", arc, obj])
        unit_arcs[name] = arc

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
    libitm_a = os.path.join(work, "libitm.a")
    run(["ar", "rcs", libitm_a] + flat)
    print("assembled", libitm_a, os.path.getsize(libitm_a), "bytes,", len(flat), "objects")

    smoke = os.path.join(work, "smoke.cc")
    open(smoke, "w").write(SMOKE_CC)
    so = os.path.join(work, "smoke.o")
    cmd = ["g++", "-O1", "-std=gnu++0x", "-fgnu-tm"] + ["-I" + d for d in inc] + \
          ["-c", smoke, "-o", so]
    r = run(cmd)
    if r.returncode != 0:
        print("FAIL compile smoke")
        print(r.stderr[:3000])
        return 1
    exe = os.path.join(work, "smoke")
    r = run(["g++", "-o", exe, so, libitm_a, "-lpthread"])
    if r.returncode != 0:
        print("FAIL link smoke")
        print(r.stderr[:3000])
        return 1
    r = run([exe], cwd=work)
    if r.returncode != 0 or "LIBITM SMOKE OK" not in r.stdout:
        print("FAIL run smoke")
        print(r.stdout[-1500:], r.stderr[-1500:])
        return 1
    print("smoke:", r.stdout.strip().splitlines()[-1])
    print("PROOF OK: %d units (%d TUs) compile, assemble, link and run"
          % (len(unit_arcs), len(unit_objs)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
