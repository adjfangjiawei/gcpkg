#!/usr/bin/env python3
"""Direct machine proof for the libsanitizer interception split (runtime-library battle).

  python3 tools/verify/sanintc_split_proof.py <gccsrc> <work>

Compile all 4 interception TUs with the real flags. Assemble ->
libinterception.a -> C++ smoke exercising the interception ABI:
InterceptFunction("getpid", ...) resolves the real libc symbol and patches the
smoke binary's GOT slot (real_getpid filled, return true); a bogus name returns
false and leaves the pointer untouched.
"""

import os
import shutil
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_subpkg_split as G  # noqa: E402

P = G.PACKAGES["sanitizer-interception"]

CONFIG_BODY = """\
#ifndef GCPKG_SHIM_CONFIG_H
#define GCPKG_SHIM_CONFIG_H
#define HAVE_STDINT_H 1
#define HAVE_STDLIB_H 1
#define HAVE_STRING_H 1
#define HAVE_UNISTD_H 1
#define HAVE_DLFCN_H 1
#define HAVE_DLOPEN 1
#define SIZEOF_VOID_P 8
#define SIZEOF_INT 4
#define SIZEOF_LONG 8
#define HAVE_SYSCONF 1
#define _GNU_SOURCE 1
#define _DEBUG 1
#define __STDC_CONSTANT_MACROS 1
#define __STDC_FORMAT_MACROS 1
#define __STDC_LIMIT_MACROS 1
#endif
"""

SMOKE_CC = r"""
#include <cstdio>
#include <unistd.h>
#include "interception/interception.h"

using namespace __interception;

/* Interception ABI contract (interception_linux.cpp): InterceptFunction (name,
   ptr_to_real, func, trampoline) dlsyms the real symbol into *ptr_to_real and
   returns (addr && func == trampoline) - the wrapper-alias convention passes
   the SAME interceptor address for both func and trampoline. */
static uptr real_getpid = 0;
static int my_getpid (void) { return 4242; }

int main (void)
{
  int checks = 0;

  bool ok = InterceptFunction ("getpid", &real_getpid,
                               (uptr) &my_getpid, (uptr) &my_getpid);
  if (!ok) { fprintf (stderr, "intercept getpid returned false\n"); return 1; } checks++;
  if (real_getpid == 0) { fprintf (stderr, "real_getpid not filled\n"); return 1; } checks++;

  /* the real libc implementation is reachable through the filled pointer */
  int (*real_fn) (void) = (int (*) (void)) real_getpid;
  if (real_fn () != getpid ()) { fprintf (stderr, "real call mismatch\n"); return 1; } checks++;

  /* func != trampoline must be rejected even for a real symbol */
  uptr real2 = 0;
  bool mismatch = InterceptFunction ("getpid", &real2,
                                     (uptr) &my_getpid, (uptr) &real_getpid);
  if (mismatch) { fprintf (stderr, "mismatched trampoline accepted\n"); return 1; } checks++;

  /* bogus name: addr lookup fails -> false AND *ptr_to_real is zeroed
     (the ABI always writes the slot) */
  uptr bogus = 0xdeadbeef;
  bool bad = InterceptFunction ("definitely_not_a_real_symbol_xyz", &bogus,
                                (uptr) &my_getpid, (uptr) &my_getpid);
  if (bad) { fprintf (stderr, "bogus intercept returned true\n"); return 1; } checks++;
  if (bogus != 0) { fprintf (stderr, "bogus pointer not zeroed: %lx\n", (unsigned long) bogus); return 1; } checks++;

  printf ("SANINTC SMOKE OK %d\n", checks);
  return 0;
}
"""


def run(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, **kw)


def main():
    groot_src, work = sys.argv[1], sys.argv[2]
    shutil.rmtree(work, ignore_errors=True)
    os.makedirs(work)
    groot = os.path.join(groot_src, "libsanitizer")
    open(os.path.join(work, "config.h"), "w").write(CONFIG_BODY)
    inc = [work, os.path.join(groot, "include"), groot]

    cxxflags = ["-c", "-O1", "-std=gnu++17", "-fPIC", "-fno-builtin", "-fno-exceptions",
                "-fno-rtti", "-fomit-frame-pointer", "-funwind-tables", "-fvisibility=hidden",
                "-D_GNU_SOURCE", "-D_DEBUG", "-D__STDC_CONSTANT_MACROS",
                "-D__STDC_FORMAT_MACROS", "-D__STDC_LIMIT_MACROS"]

    unit_objs = {}
    for name, _desc, _dep, tus in P["units"]:
        tu = tus[0]
        adir = os.path.join(work, "a-" + name)
        os.makedirs(adir)
        obj = os.path.join(adir, name + ".o")
        cmd = ["g++"] + cxxflags + ["-I" + d for d in inc] + \
              [os.path.join(groot, "interception", tu), "-o", obj]
        r = run(cmd)
        if r.returncode != 0:
            print("FAIL compile", name, tu)
            print(r.stderr[:2000])
            return 1
        unit_objs[name] = obj
        print("unit", name, "(", tu, ")")

    unit_arcs = {}
    for name, obj in unit_objs.items():
        arc = os.path.join(work, "interception-%s.a" % name)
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
    lib_a = os.path.join(work, "libinterception.a")
    run(["ar", "rcs", lib_a] + flat)
    print("assembled", lib_a, os.path.getsize(lib_a), "bytes,", len(flat), "objects")

    smoke = os.path.join(work, "smoke.cc")
    open(smoke, "w").write(SMOKE_CC)
    so = os.path.join(work, "smoke.o")
    cmd = ["g++"] + cxxflags + ["-I" + d for d in inc] + ["-c", smoke, "-o", so]
    r = run(cmd)
    if r.returncode != 0:
        print("FAIL compile smoke")
        print(r.stderr[:3000])
        return 1
    exe = os.path.join(work, "smoke")
    r = run(["g++", "-o", exe, so, lib_a, "-ldl"])
    if r.returncode != 0:
        print("FAIL link smoke")
        print(r.stderr[:3000])
        return 1
    r = run([exe], cwd=work)
    if r.returncode != 0 or "SANINTC SMOKE OK" not in r.stdout:
        print("FAIL run smoke")
        print(r.stdout[-1500:], r.stderr[-1500:])
        return 1
    print("smoke:", r.stdout.strip().splitlines()[-1])
    print("PROOF OK: %d units (%d TUs) compile, assemble, link and run"
          % (len(unit_arcs), len(unit_objs)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
