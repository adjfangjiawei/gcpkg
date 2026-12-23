#!/usr/bin/env python3
"""Direct machine proof for the libcc1 atomic split (task 6).

  python3 tools/verify/libcc1_split_proof.py <gccsrc> <work>

Compile the 8 oracle-clean TUs (6 atoms: proto bundle + names + findcomp +
compiler + libcc1 + libcp1) -> per-unit .a -> thin assembly libcc1.a ->
C++ client-API smoke with force-link anchors + a real wire round-trip
(connection/marshall over a socketpair), protocol-name table read, and the
compiler discovery chain (compiler->findcomp->regex).

The 3 plugin-side boundary TUs (context/libcc1plugin/libcp1plugin) are
catalogued but compile-deferred: they reach the documented GENERATED chain
gcc-plugin.h -> system.h -> coretypes.h -> backend.h -> insn-modes.h
(same boundary class as genoptions/genconditions; see
docs/GCC_GRANULARITY_DAMAGE.md compile-deferred list).
"""

import os
import shutil
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_subpkg_split as G  # noqa: E402
import gen_libiberty_split as GI  # noqa: E402

P = G.PACKAGES["libcc1"]
BOUNDARY = {"context", "libcc1plugin", "libcp1plugin"}

CONFIG_BODY = """\
#ifndef GCPKG_SHIM_CONFIG_H
#define GCPKG_SHIM_CONFIG_H
#define HAVE_ALLOCA 1
#define HAVE_ALLOCA_H 1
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
#define HAVE_STRSIGNAL 1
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
#define LOCALEDIR "/usr/share/locale"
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

# Documented build-dependency stand-in (shipped build stages host gmp headers).
# system.h's inline auto_mpz class needs exactly mpz_t/mpz_ptr plus
# mpz_init/mpz_clear declarations; libcc1 sources themselves use no GMP.
GMP_BODY = """\
#ifndef GCPKG_SHIM_GMP_H
#define GCPKG_SHIM_GMP_H
typedef struct { int _; } __mpz_struct;
typedef __mpz_struct mpz_t[1];
typedef __mpz_struct *mpz_ptr;
typedef const __mpz_struct *mpz_srcptr;
typedef struct { int _; } __mpq_struct;
typedef __mpq_struct mpq_t[1];
typedef __mpq_struct *mpq_ptr;
typedef const __mpq_struct *mpq_srcptr;
void mpz_init (mpz_ptr);
void mpz_clear (mpz_ptr);
#endif
"""

SMOKE_CXX = r"""
#include <config.h>
#include <cc1plugin-config.h>
#include <cstdio>
#include <cstring>
#include <string>
#include "system.h"
#include "libiberty.h"
#include "xregex.h"
#include "connection.hh"
#include "callbacks.hh"
#include "marshall.hh"
#include "names.hh"
#include "compiler.hh"
#include "findcomp.hh"
#include <sys/socket.h>
#include <cstdio>
#include <cstring>
#include <string>

// force-link anchors: the two exported frontend vtables (libcc1/libcp1 TUs;
// opaque bytes - their struct type is TU-private, export surface is libcc1.sym)
extern "C" char gcc_c_fe_context[];
extern "C" char gcc_cp_fe_context[];

static cc1_plugin::status smoke_cb (cc1_plugin::connection *) { return cc1_plugin::OK; }

int main ()
{
  void *anchors[2] = { gcc_c_fe_context, gcc_cp_fe_context };

  // proto unit runtime: wire round-trip over a socketpair (connection+marshall)
  int sv[2];
  if (socketpair (AF_UNIX, SOCK_STREAM, 0, sv) != 0)
    { fprintf (stderr, "socketpair fail\n"); return 1; }
  cc1_plugin::connection w (sv[0]), r (sv[1]);
  if (cc1_plugin::marshall_intlike (&w, 42) != cc1_plugin::OK)
    { fprintf (stderr, "marshall fail\n"); return 1; }
  cc1_plugin::protocol_int v = 0;
  if (cc1_plugin::unmarshall_intlike (&r, &v) != cc1_plugin::OK || v != 42)
    { fprintf (stderr, "roundtrip fail v=%llu\n", (unsigned long long) v); return 1; }

  // callbacks unit runtime: callback registry through the connection
  w.add_callback ("smoke", smoke_cb);

  // names unit runtime: protocol method-name table (gcc-c-fe.def table)
  if (strcmp (cc1_plugin::c::build_decl, "build_decl") != 0)
    { fprintf (stderr, "name table '%s'\n", cc1_plugin::c::build_decl); return 1; }

  // findcomp unit runtime: compiler discovery (may legitimately find nothing)
  regex_t re;
  if (xregcomp (&re, "cc1", 0) == 0)
    {
      std::string found;
      bool ok = find_compiler (re, &found);
      fprintf (stderr, "find_compiler: %d '%s'\n", (int) ok, found.c_str ());
      xregfree (&re);
    }

  // compiler unit runtime: compiler::find over the findcomp chain
  cc1_plugin::compiler comp (false);
  std::string comp_out;
  char *cf = comp.find ("cc1", comp_out);
  fprintf (stderr, "compiler::find: '%s'\n", cf ? cf : "(null)");
  if (cf) free (cf);

  close (sv[0]);
  close (sv[1]);
  if (anchors[0] == nullptr || anchors[1] == nullptr) return 1;  // keep anchors live
  printf ("LIBCC1 SMOKE OK %llu\n", (unsigned long long) v);
  return 0;
}
"""


def run(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, **kw)


def main():
    groot_src, work = sys.argv[1], sys.argv[2]
    shutil.rmtree(work, ignore_errors=True)
    os.makedirs(work)
    for alias in ("config.h", "cc1plugin-config.h", "gstdint.h", "localedir.h"):
        open(os.path.join(work, alias), "w").write(CONFIG_BODY)
    open(os.path.join(work, "gmp.h"), "w").write(GMP_BODY)

    inc = [work,
           os.path.join(groot_src, "include"),
           os.path.join(groot_src, "gcc"),
           os.path.join(groot_src, "libcc1")]

    unit_arcs = {}
    ntu = 0
    for name, _desc, _deps, tus in P["units"]:
        if name in BOUNDARY:
            print("boundary unit", name, "catalogued, compile-deferred (insn-modes.h chain)")
            continue
        adir = os.path.join(work, "a-" + name)
        os.makedirs(adir)
        objs = []
        for tu in tus:
            src = os.path.join(groot_src, "libcc1", tu)
            obj = os.path.join(adir, tu.replace(".cc", ".o"))
            cmd = ["g++", "-c", "-O1", "-std=gnu++17", "-DHAVE_CONFIG_H"]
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
        arc = os.path.join(work, "libcc1-%s.a" % name)
        run(["ar", "rcs", arc] + objs)
        unit_arcs[name] = arc
        print("unit", name, "(%d TU)" % len(tus))

    # thin assembly like assemble_library (client set = libcc1.la source set)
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
    libcc1_a = os.path.join(work, "libcc1.a")
    run(["ar", "rcs", libcc1_a] + flat)
    print("assembled", libcc1_a, os.path.getsize(libcc1_a), "bytes,", len(flat), "objects")

    # libiberty cross-dependency closure (frozen cross edges; whole-port
    # boundary markers like "ports/gcc--gnu/libiberty" are not unit names)
    need = set()
    for name, vals in P.get("external", {}).items():
        if name in BOUNDARY:
            continue
        for v in vals:
            if "/" in v:
                continue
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
    print("libiberty closure: %d units, %d objects (regex from source via xregex.h)"
          % (len(need), len(ib_objs)))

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
    r = run(["g++", "-o", exe, so, libcc1_a, iberty_a])
    if r.returncode != 0:
        print("FAIL link smoke")
        print(r.stderr[:3000])
        return 1
    r = run([exe], cwd=work)
    if r.returncode != 0 or "LIBCC1 SMOKE OK" not in r.stdout:
        print("FAIL run smoke")
        print(r.stdout[-1500:], r.stderr[-1500:])
        return 1
    print("smoke:", r.stdout.strip().splitlines()[-1])
    print("PROOF OK: %d client atoms (%d TUs) compile, assemble, link and run; "
          "3 boundary TUs catalogued (compile-deferred)"
          % (len(unit_arcs), ntu))
    return 0


if __name__ == "__main__":
    sys.exit(main())
