#!/usr/bin/env python3
"""Direct machine proof for the libdecnumber atomic split (task 6).

  python3 tools/verify/libdecnumber_split_proof.py <gccsrc> <work>

Flow (mirrors libiberty_split_proof.py):
  1. render config.h + gstdint.h + cc1plugin-config.h (same body, engine also_as parity)
  2. compile all 12 unit TUs (dpd + bid variants + bid support) -> per-unit .a
  3. thin assembly of the DEFAULT (dpd) 5 members -> libdecnumber.a
     + thin assembly of the BID combination -> libdecnumber-bid.a
  4. smoke link+run against BOTH assemblies (decNumber arithmetic + decimalXX API)
"""

import os
import shutil
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_subpkg_split as G  # noqa: E402

P = G.PACKAGES["libdecnumber"]

CONFIG_BODY = """\
#ifndef GCPKG_SHIM_CONFIG_H
#define GCPKG_SHIM_CONFIG_H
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
#endif
"""

SMOKE_DPD = """\
#define DECNUMDIGITS 34
#include "decNumber.h"
#include "decContext.h"
#include "dpd/decimal32.h"
#include "dpd/decimal64.h"
#include "dpd/decimal128.h"
#include <stdio.h>
#include <string.h>

int main(void) {
    decContext set;
    decContextDefault(&set, DEC_INIT_BASE);
    set.digits = 20;
    decNumber a, b, r;
    char buf[64];
    decNumberFromString(&a, "1.5", &set);
    decNumberFromString(&b, "2.25", &set);
    decNumberAdd(&r, &a, &b, &set);
    decNumberToString(&r, buf);
    if (strcmp(buf, "3.75") != 0) { fprintf(stderr, "decNumber add got %s\\n", buf); return 1; }

    decimal64 d64;
    char b64[64];
    decNumber n64;
    decimal64FromString(&d64, "0.125", &set);
    decimal64ToString(&d64, b64);
    if (strcmp(b64, "0.125") != 0) { fprintf(stderr, "decimal64 got %s\\n", b64); return 1; }
    decimal64ToNumber(&d64, &n64);
    decNumberToString(&n64, buf);
    if (strcmp(buf, "0.125") != 0) { fprintf(stderr, "decimal64ToNumber got %s\\n", buf); return 1; }

    decimal128 d128;
    char b128[64];
    decimal128FromString(&d128, "12345.6789", &set);
    decimal128ToString(&d128, b128);
    if (strcmp(b128, "12345.6789") != 0) { fprintf(stderr, "decimal128 got %s\\n", b128); return 1; }

    decimal32 d32;
    char b32[64];
    decimal32FromString(&d32, "7", &set);
    decimal32ToString(&d32, b32);
    if (strcmp(b32, "7") != 0) { fprintf(stderr, "decimal32 got %s\\n", b32); return 1; }

    printf("DECNUMBER DPD SMOKE OK %s %s %s %s\\n", buf, b64, b128, b32);
    return 0;
}
"""

SMOKE_BID = """\
#define DECNUMDIGITS 34
#include "decNumber.h"
#include "decContext.h"
#include "bid/decimal32.h"
#include "bid/decimal64.h"
#include "bid/decimal128.h"
#include <stdio.h>
#include <string.h>

int main(void) {
    decContext set;
    decContextDefault(&set, DEC_INIT_BASE);
    set.digits = 20;
    decimal64 d64;
    char b64[64];
    decimal64FromString(&d64, "0.125", &set);
    decimal64ToString(&d64, b64);
    if (strcmp(b64, "0.125") != 0) { fprintf(stderr, "bid decimal64 got %s\\n", b64); return 1; }
    decimal128 d128;
    char b128[64];
    decimal128FromString(&d128, "12345.6789", &set);
    decimal128ToString(&d128, b128);
    if (strcmp(b128, "12345.6789") != 0) { fprintf(stderr, "bid decimal128 got %s\\n", b128); return 1; }
    printf("DECNUMBER BID SMOKE OK %s %s\\n", b64, b128);
    return 0;
}
"""


def run(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, **kw)


def thin_assemble(work, name, arcs):
    merge = os.path.join(work, "merge-" + name)
    os.makedirs(merge)
    flat = []
    for idx, arc in enumerate(arcs):
        sub = os.path.join(merge, "a%03d" % idx)
        os.makedirs(sub)
        run(["ar", "x", os.path.abspath(arc)], cwd=sub)
        for fn in sorted(os.listdir(sub)):
            if fn.endswith(".o"):
                dst = os.path.join(merge, "a%03d_%s" % (idx, fn))
                shutil.move(os.path.join(sub, fn), dst)
                flat.append(dst)
    out = os.path.join(work, name)
    for i in range(0, len(flat), 80):
        run(["ar", "rcs" if i == 0 else "rs", out] + flat[i:i + 80])
    print("assembled", out, os.path.getsize(out), "bytes,", len(flat), "objects")
    return out


def main():
    groot_src, work = sys.argv[1], sys.argv[2]
    shutil.rmtree(work, ignore_errors=True)
    os.makedirs(work)
    for alias in ("config.h", "gstdint.h", "cc1plugin-config.h"):
        open(os.path.join(work, alias), "w").write(CONFIG_BODY)

    inc = [work, os.path.join(groot_src, "include"), os.path.join(groot_src, "libdecnumber")]

    unit_arcs = {}
    for name, _desc, _deps, tus in P["units"]:
        adir = os.path.join(work, "a-" + name)
        os.makedirs(adir)
        objs = []
        for tu in tus:
            src = os.path.join(groot_src, "libdecnumber", tu)
            obj = os.path.join(adir, tu.replace("/", "_").replace(".c", ".o"))
            cmd = ["gcc", "-c", "-O1", "-std=gnu99", "-DHAVE_CONFIG_H"]
            for d in inc:
                cmd += ["-I", d]
            cmd += [src, "-o", obj]
            r = run(cmd)
            if r.returncode != 0:
                print("FAIL compile", name, tu)
                print(r.stderr[:2000])
                return 1
            objs.append(obj)
        arc = os.path.join(work, "libdecnumber-%s.a" % name)
        run(["ar", "rcs", arc] + objs)
        unit_arcs[name] = arc
        print("unit", name, "(%d TU)" % len(tus))

    default_a = thin_assemble(work, "libdecnumber.a",
                              [unit_arcs[n] for n in P["assembly"]])
    bid_a = thin_assemble(work, "libdecnumber-bid.a",
                          [unit_arcs["decNumber"], unit_arcs["decContext"],
                           unit_arcs["decimal32-bid"], unit_arcs["decimal64-bid"],
                           unit_arcs["decimal128-bid"], unit_arcs["bid2dpd-dpd2bid"],
                           unit_arcs["host-ieee32"], unit_arcs["host-ieee64"],
                           unit_arcs["host-ieee128"]])

    for tag, smoke_src, lib in (("dpd", SMOKE_DPD, default_a), ("bid", SMOKE_BID, bid_a)):
        smoke = os.path.join(work, "smoke-%s.c" % tag)
        open(smoke, "w").write(smoke_src)
        so = os.path.join(work, "smoke-%s.o" % tag)
        cmd = ["gcc", "-O1", "-std=gnu99", "-DHAVE_CONFIG_H"]
        for d in inc:
            cmd += ["-I", d]
        cmd += ["-c", smoke, "-o", so]
        r = run(cmd)
        if r.returncode != 0:
            print("FAIL compile smoke", tag)
            print(r.stderr[:3000])
            return 1
        exe = os.path.join(work, "smoke-" + tag)
        r = run(["gcc", "-o", exe, so, lib])
        if r.returncode != 0:
            print("FAIL link smoke", tag)
            print(r.stderr[:3000])
            return 1
        r = run([exe])
        if r.returncode != 0 or "SMOKE OK" not in r.stdout:
            print("FAIL run smoke", tag)
            print(r.stdout[-1500:], r.stderr[-1500:])
            return 1
        print("smoke:", r.stdout.strip().splitlines()[-1])
    print("PROOF OK: %d units compile, both variant assemblies link and run" % len(P["units"]))
    return 0


if __name__ == "__main__":
    sys.exit(main())
