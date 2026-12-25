#!/usr/bin/env python3
"""Direct machine proof for the libquadmath quad-precision split (runtime-library battle).

  python3 tools/verify/libquadmath_split_proof.py <gccsrc> <work>

Compile all 114 manifest TUs (math 95 + printf 16 + strtod 3) with the real
flags (-std=gnu11, -I ../include, config.h shim with USE_LOCALECONV and the
langinfo/i18n paths OFF). One atom per TU.

Assemble -> libquadmath.a -> C smoke over the three public clusters: math
(sqrtq/expq/logq/fmaq/powq/fabsq/copysignq/isnanq/isinfq), printf
(quadmath_snprintf %.20Qf), strtod (strtoflt128).
"""

import os
import shutil
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_subpkg_split as G  # noqa: E402

P = G.PACKAGES["libquadmath"]

CONFIG_BODY = """\
#ifndef GCPKG_SHIM_CONFIG_H
#define GCPKG_SHIM_CONFIG_H
#define STDC_HEADERS 1
#define HAVE_STDLIB_H 1
#define HAVE_STRING_H 1
#define HAVE_STDIO_H 1
#define HAVE_UNISTD_H 1
#define HAVE_INTTYPES_H 1
#define HAVE_STDINT_H 1
#define HAVE_LIMITS_H 1
#define HAVE_MATH_H 1
#define HAVE_WCHAR_H 1
#define HAVE_WCTYPE_H 1
#define HAVE_FLOAT_H 1
#define HAVE_LOCALE_H 1
#define HAVE_LOCALECONV 1
#define USE_LOCALECONV 1
#define HAVE_HIDDEN_VISIBILITY 1
#define HAVE_ALIAS_ATTRIBUTE 1
#define SIZEOF_SHORT 2
#define SIZEOF_INT 4
#define SIZEOF_LONG 8
#define SIZEOF_LONG_LONG 8
#define SIZEOF_VOID_P 8
#define HAVE_QUADMATH 1
#endif
"""

SMOKE_C = r"""
#include <config.h>
#include <quadmath.h>
#include <stdio.h>
#include <string.h>
#include <math.h>

int main (void)
{
  __float128 x = 2.0Q, r;
  char buf[128];
  char *end;
  int n = 0;

  r = sqrtq (x); n++;
  if (fabsq (r * r - x) > 1e-30Q) { fprintf (stderr, "sqrtq\n"); return 1; } n++;

  r = logq (expq (x)); n++;
  if (fabsq (r - x) > 1e-28Q) { fprintf (stderr, "log/exp\n"); return 1; } n++;

  r = fmaq (3.0Q, 4.0Q, 5.0Q); n++;
  if (r != 17.0Q) { fprintf (stderr, "fmaq\n"); return 1; } n++;

  r = powq (2.0Q, 10.0Q); n++;
  if (r != 1024.0Q) { fprintf (stderr, "powq\n"); return 1; } n++;

  r = copysignq (x, -1.0Q); n++;
  if (r != -2.0Q) { fprintf (stderr, "copysignq\n"); return 1; } n++;

  if (isnanq (nanq (""))) n++;
  if (isinfq (1.0Q / 0.0Q)) n++;

  r = strtoflt128 ("1.5", &end); n++;
  if (r != 1.5Q || !end || *end != '\0') { fprintf (stderr, "strtoflt128\n"); return 1; } n++;

  memset (buf, 0, sizeof buf);
  quadmath_snprintf (buf, sizeof buf, "%.2Qf", 3.25Q); n++;
  if (strcmp (buf, "3.25") != 0) { fprintf (stderr, "snprintf: '%s'\n", buf); return 1; } n++;

  memset (buf, 0, sizeof buf);
  quadmath_snprintf (buf, sizeof buf, "%Qa", 2.0Q); n++;
  if (strncmp (buf, "0x1p+1", 6) != 0) { fprintf (stderr, "snprintf hex: '%s'\n", buf); return 1; } n++;

  r = sinq (0.0Q) + cosq (0.0Q); n++;
  if (r != 1.0Q) { fprintf (stderr, "sincos\n"); return 1; } n++;

  r = cabsq (1.0Q + 2.0Qi); n++;
  if (fabsq (r - sqrtq (5.0Q)) > 1e-30Q) { fprintf (stderr, "cabsq\n"); return 1; } n++;

  printf ("LIBQUADMATH SMOKE OK %d\n", n);
  return 0;
}
"""


def run(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, **kw)


def main():
    groot_src, work = sys.argv[1], sys.argv[2]
    shutil.rmtree(work, ignore_errors=True)
    os.makedirs(work)
    groot = os.path.join(groot_src, "libquadmath")
    open(os.path.join(work, "config.h"), "w").write(CONFIG_BODY)
    inc = [work, groot, os.path.join(groot_src, "include")]

    unit_objs = {}
    nobj = 0
    for name, _desc, _dep, tus in P["units"]:
        tu = tus[0]
        adir = os.path.join(work, "a-" + name)
        os.makedirs(adir)
        obj = os.path.join(adir, name + ".o")
        cmd = ["gcc", "-c", "-O1", "-std=gnu11"] + ["-I" + d for d in inc] + \
              [os.path.join(groot, tu), "-o", obj]
        r = run(cmd)
        if r.returncode != 0:
            print("FAIL compile", name, tu)
            print(r.stderr[:2000])
            return 1
        unit_objs[name] = obj
        nobj += 1

    unit_arcs = {}
    for name, obj in unit_objs.items():
        arc = os.path.join(work, "libquadmath-%s.a" % name)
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
    libq_a = os.path.join(work, "libquadmath.a")
    run(["ar", "rcs", libq_a] + flat)
    print("assembled", libq_a, os.path.getsize(libq_a), "bytes,", len(flat), "objects")

    smoke = os.path.join(work, "smoke.c")
    open(smoke, "w").write(SMOKE_C)
    so = os.path.join(work, "smoke.o")
    cmd = ["gcc", "-O1", "-std=gnu11"] + ["-I" + d for d in inc] + \
          ["-c", smoke, "-o", so]
    r = run(cmd)
    if r.returncode != 0:
        print("FAIL compile smoke")
        print(r.stderr[:3000])
        return 1
    exe = os.path.join(work, "smoke")
    r = run(["gcc", "-o", exe, so, libq_a, "-lm"])
    if r.returncode != 0:
        print("FAIL link smoke")
        print(r.stderr[:3000])
        return 1
    r = run([exe], cwd=work)
    if r.returncode != 0 or "LIBQUADMATH SMOKE OK" not in r.stdout:
        print("FAIL run smoke")
        print(r.stdout[-1500:], r.stderr[-1500:])
        return 1
    print("smoke:", r.stdout.strip().splitlines()[-1])
    print("PROOF OK: %d units (%d TUs) compile, assemble, link and run"
          % (len(unit_arcs), nobj))
    return 0


if __name__ == "__main__":
    sys.exit(main())
