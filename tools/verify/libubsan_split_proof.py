#!/usr/bin/env python3
"""Direct machine proof for the libubsan undefined-behavior sanitizer split.

  python3 tools/verify/libubsan_split_proof.py <gccsrc> <work>

Compile all 10 ubsan TUs with the real flags (handlers_cxx/type_hash/
type_hash_itanium with the -frtti override). Assemble -> libubsan.a plus the
LIBADD face (sanitizer-common + interception archives).

Smoke: a REAL undefined-behavior program compiled -fsanitize=signed-integer-
-overflow calls __ubsan_handle_add_overflow; our assembled runtime reports it,
and the smoke overrides the documented embedder hook __ubsan_on_report to count
reports and read __ubsan_get_current_report_data (issue kind/filename/line).
"""

import os
import shutil
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_subpkg_split as G  # noqa: E402

P = G.PACKAGES["libubsan"]

CONFIG_BODY = """\
#ifndef GCPKG_SHIM_CONFIG_H
#define GCPKG_SHIM_CONFIG_H
#define HAVE_STDINT_H 1
#define HAVE_STDLIB_H 1
#define HAVE_STRING_H 1
#define HAVE_UNISTD_H 1
#define HAVE_SYS_TYPES_H 1
#define HAVE_SYS_STAT_H 1
#define HAVE_DLFCN_H 1
#define HAVE_DLOPEN 1
#define HAVE_SOCKLEN_T 1
#define HAVE_FSTATAT 1
#define HAVE_GETLINE 1
#define HAVE_I_PRIX64 1
#define HAVE_LP64 1
#define SIZEOF_VOID_P 8
#define SIZEOF_INT 4
#define SIZEOF_LONG 8
#define SIZEOF_LONG_LONG 8
#define SIZEOF_SHORT 2
#define HAVE_CLOCK_GETTIME 1
#define HAVE_CLOCK_GETRES 1
#define HAVE_PTHREAD 1
#define HAVE_GETPAGESIZE 1
#define HAVE_SYSCONF 1
#define HAVE_GETAUXVAL 1
#define HAVE_ELF_H 1
#define HAVE_SYS_MMAN_H 1
#define HAVE_SYS_SYSCALL_H 1
#define HAVE_SYS_TIME_H 1
#define HAVE_SYS_PRCTL_H 1
#define SANITIZER_LIBBACKTRACE 1
#define SANITIZER_CP_DEMANGLE 1
#define SANITIZER_CAN_USE_ALLOCATOR64 1
#define _GNU_SOURCE 1
#define _DEBUG 1
#define __STDC_CONSTANT_MACROS 1
#define __STDC_FORMAT_MACROS 1
#define __STDC_LIMIT_MACROS 1
#define PIC 1
#define CAN_SANITIZE_UB 1
#define UBSAN_CAN_USE_CXXABI 1
#endif
"""

BACKTRACE_SUPPORTED = """\
#define BACKTRACE_SUPPORTED 1
#define BACKTRACE_USES_MALLOC 1
#define BACKTRACE_SUPPORTS_THREADS 1
#define BACKTRACE_SUPPORTS_DATA 1
"""

# the UB-triggering translation unit: gcc instruments it to call
# __ubsan_handle_add_overflow in OUR assembled runtime
UB_CC = r"""
int trigger_overflow (int x)
{
  return x + 1;   /* signed overflow when x == INT_MAX */
}
"""

SMOKE_CC = r"""
#include <cstdio>
#include <cstring>
#include <climits>

extern "C" {
int trigger_overflow (int x);
void __ubsan_on_report (void);
void __ubsan_get_current_report_data (const char **OutIssueKind,
                                      const char **OutMessage,
                                      const char **OutFilename,
                                      unsigned *OutLine, unsigned *OutCol,
                                      char **OutMemoryAddr);
}

/* documented embedder override point: the runtime calls this after each report */
static int g_reports = 0;
static char g_kind[64] = {0};
static char g_file[128] = {0};
static unsigned g_line = 0;

extern "C" void __ubsan_on_report (void)
{
  const char *kind = 0, *msg = 0, *file = 0;
  unsigned line = 0, col = 0;
  char *addr = 0;
  __ubsan_get_current_report_data (&kind, &msg, &file, &line, &col, &addr);
  g_reports++;
  if (kind) { strncpy (g_kind, kind, sizeof g_kind - 1); }
  if (file) { strncpy (g_file, file, sizeof g_file - 1); }
  g_line = line;
}

int main (void)
{
  int checks = 0;

  if (g_reports != 0) { fprintf (stderr, "reports before trigger\n"); return 1; } checks++;

  volatile int big = INT_MAX;
  volatile int r = trigger_overflow (big);
  if (r != INT_MIN) { fprintf (stderr, "wrap result: %d\n", r); return 1; } checks++;

  if (g_reports != 1) { fprintf (stderr, "reports: %d\n", g_reports); return 1; } checks++;
  if (strcmp (g_kind, "signed-integer-overflow") != 0) { fprintf (stderr, "kind: '%s'\n", g_kind); return 1; } checks++;
  if (strstr (g_file, "ub.c") == 0) { fprintf (stderr, "file: '%s'\n", g_file); return 1; } checks++;
  if (g_line < 3 || g_line > 5) { fprintf (stderr, "line: %u\n", g_line); return 1; } checks++;

  printf ("LIBUBSAN SMOKE OK %d kind=%s file=%s line=%u\n", checks, g_kind, g_file, g_line);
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
    open(os.path.join(work, "backtrace-supported.h"), "w").write(BACKTRACE_SUPPORTED)

    inc = [work, os.path.join(groot, "include"), groot,
           "-isystem", os.path.join(groot, "include", "system"),
           os.path.join(groot_src, "libbacktrace"),
           os.path.join(groot_src, "include")]
    rename_hdr = os.path.join(groot, "libbacktrace", "backtrace-rename.h")

    cxxflags = ["-c", "-O1", "-std=gnu++17", "-fPIC", "-fno-builtin", "-fno-exceptions",
                "-fno-rtti", "-fomit-frame-pointer", "-funwind-tables", "-fvisibility=hidden",
                "-D_GNU_SOURCE", "-D_DEBUG", "-D__STDC_CONSTANT_MACROS", "-D__STDC_FORMAT_MACROS",
                "-D__STDC_LIMIT_MACROS", "-DSANITIZER_LIBBACKTRACE", "-DSANITIZER_CP_DEMANGLE",
                "-DPIC", "-DCAN_SANITIZE_UB=1", "-DUBSAN_CAN_USE_CXXABI=1"]

    rtti_units = {"ubsan_handlers_cxx", "ubsan_type_hash", "ubsan_type_hash_itanium"}
    unit_objs = {}
    for name, _desc, _dep, tus in P["units"]:
        tu = tus[0]
        adir = os.path.join(work, "a-" + name)
        os.makedirs(adir)
        obj = os.path.join(adir, name + ".o")
        extra = ["-frtti"] if name in rtti_units else []
        cmd = ["g++"] + cxxflags + extra + ["-I" + d if not d.startswith("-") else d for d in inc] + \
              ["-include", rename_hdr, os.path.join(groot, "ubsan", tu), "-o", obj]
        r = run(cmd)
        if r.returncode != 0:
            print("FAIL compile", name, tu)
            print(r.stderr[:2000])
            return 1
        unit_objs[name] = obj

    unit_arcs = {}
    for name, obj in unit_objs.items():
        arc = os.path.join(work, "libubsan-%s.a" % name)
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
    lib_a = os.path.join(work, "libubsan.a")
    run(["ar", "rcs", lib_a] + flat)
    print("assembled", lib_a, os.path.getsize(lib_a), "bytes,", len(flat), "objects")

    supp = {}
    for pkg, subdir, outname in (("sanitizer-common", "sanitizer_common", "libsanitizer_common.a"),
                                 ("sanitizer-interception", "interception", "libinterception.a")):
        PP = G.PACKAGES[pkg]
        objs = []
        for name, _d, _dep, tus in PP["units"]:
            tu = tus[0]
            obj = os.path.join(work, "%s-%s.o" % (pkg, name))
            cmd = ["g++"] + cxxflags + ["-I" + d if not d.startswith("-") else d for d in inc] + \
                  ["-include", rename_hdr, os.path.join(groot, subdir, tu), "-o", obj]
            r = run(cmd)
            if r.returncode != 0:
                print("FAIL support compile", pkg, name)
                print(r.stderr[:2000])
                return 1
            objs.append(obj)
        arc = os.path.join(work, outname)
        run(["ar", "rcs", arc] + objs)
        supp[pkg] = arc
        print("assembled", arc, os.path.getsize(arc), "bytes,", len(objs), "objects")

    # UB-triggering unit compiled WITH the sanitizer instrumentation
    ub_c = os.path.join(work, "ub.c")
    open(ub_c, "w").write(UB_CC)
    ub_o = os.path.join(work, "ub.o")
    r = run(["gcc", "-O1", "-fsanitize=signed-integer-overflow",
             "-c", ub_c, "-o", ub_o])
    if r.returncode != 0:
        print("FAIL compile ub.c")
        print(r.stderr[:2000])
        return 1

    smoke = os.path.join(work, "smoke.cc")
    open(smoke, "w").write(SMOKE_CC)
    so = os.path.join(work, "smoke.o")
    cmd = ["g++"] + cxxflags + ["-I" + d if not d.startswith("-") else d for d in inc] + \
          ["-include", rename_hdr, "-c", smoke, "-o", so]
    r = run(cmd)
    if r.returncode != 0:
        print("FAIL compile smoke")
        print(r.stderr[:3000])
        return 1
    exe = os.path.join(work, "smoke")
    libs = [so, ub_o, lib_a, supp["sanitizer-common"], supp["sanitizer-interception"],
            "-lpthread", "-ldl", "-lrt"]
    r = run(["g++", "-o", exe] + libs)
    if r.returncode != 0:
        print("FAIL link smoke")
        print(r.stderr[:3000])
        return 1
    r = run([exe], cwd=work)
    if r.returncode != 0 or "LIBUBSAN SMOKE OK" not in r.stdout:
        print("FAIL run smoke rc=%d" % r.returncode)
        print(r.stdout[-2000:], r.stderr[-2000:])
        return 1
    print("smoke:", r.stdout.strip().splitlines()[-1])
    print("PROOF OK: %d units (%d TUs) compile, assemble, link and run"
          % (len(unit_arcs), len(unit_objs)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
