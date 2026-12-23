#!/usr/bin/env python3
"""Direct machine proof for the libssp atomic split (runtime-library battle).

  python3 tools/verify/libssp_split_proof.py <gccsrc> <work>

Compile 16 units (ssp core + 14 fortify wrappers + ssp-local nonshared entry)
-> per-unit .a -> thin assembly libssp.a (15 = libssp.la source set) ->
C runtime smoke: every fortify wrapper runs safe-size, the abort paths
(__chk_fail/__stack_chk_fail) run in forked children (death = success),
and the nonshared entry is force-linked. ssp.h is configure-generated from
ssp/ssp.h.in (single substitution) - staged as a documented stand-in.
"""

import os
import shutil
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_subpkg_split as G  # noqa: E402

P = G.PACKAGES["libssp"]
NONASSEMBLED = {"ssp-local"}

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
#include <ssp/ssp.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/wait.h>

/* libssp fortify entry points (stable __*_chk ABI) */
extern void *__memcpy_chk (void *, const void *, size_t, size_t);
extern void *__memmove_chk (void *, const void *, size_t, size_t);
extern void *__mempcpy_chk (void *, const void *, size_t, size_t);
extern void *__memset_chk (void *, int, size_t, size_t);
extern char *__strcpy_chk (char *, const char *, size_t);
extern char *__strcat_chk (char *, const char *, size_t);
extern char *__stpcpy_chk (char *, const char *, size_t);
extern char *__strncpy_chk (char *, const char *, size_t, size_t);
extern char *__strncat_chk (char *, const char *, size_t, size_t);
extern int __sprintf_chk (char *, int, size_t, const char *, ...);
extern int __snprintf_chk (char *, size_t, int, size_t, const char *, ...);
extern int __vsprintf_chk (char *, int, size_t, const char *, __builtin_va_list);
extern int __vsnprintf_chk (char *, size_t, int, size_t, const char *, __builtin_va_list);
extern char *__gets_chk (char *, size_t);
/* abort-path helpers (real libssp entry points; they never return) */
extern void __chk_fail (void);
extern void __stack_chk_fail (void);
/* nonshared product entry (force-link anchor) */
extern void __stack_chk_fail_local (void);

/* returns 1 when fn() kills or fails the process (the fortify contract) */
static int dies (void (*fn) (void))
{
  pid_t p = fork ();
  if (p == 0)
    {
      fn ();
      _exit (0);      /* reaching here = the failure path did NOT fire */
    }
  int st = 0;
  waitpid (p, &st, 0);
  return WIFSIGNALED (st) || (WIFEXITED (st) && WEXITSTATUS (st) != 0);
}

/* varargs entry points (va_start requires a variadic frame) */
static int vs_helper (char *buf, size_t sz, int which, ...)
{
  __builtin_va_list ap;
  int r;
  __builtin_va_start (ap, which);
  r = which ? __vsnprintf_chk (buf, sz, 0, sz, "v%d", ap)
            : __vsprintf_chk (buf, 0, sz, "w%d", ap);
  __builtin_va_end (ap);
  return r;
}

int main (void)
{
  char buf[64], src[16];
  void *anchor = (void *) __stack_chk_fail_local;
  int n = 0;

  memset (src, 'x', sizeof src);
  /* every fortify wrapper, safe-size invocation (runtime coverage) */
  if (__memcpy_chk (buf, src, 16, sizeof buf) != buf) return 1; n++;
  if (__memmove_chk (buf, src, 16, sizeof buf) != buf) return 1; n++;
  if (__mempcpy_chk (buf, src, 16, sizeof buf) != buf + 16) return 1; n++;
  if (__memset_chk (buf, 'y', 32, sizeof buf) != buf) return 1; n++;
  buf[0] = 0;
  if (__strcpy_chk (buf, "abc", sizeof buf) != buf) return 1; n++;
  if (__strcat_chk (buf, "def", sizeof buf) != buf) return 1; n++;
  if (__stpcpy_chk (buf, "ghi", sizeof buf) != buf + 3) return 1; n++;
  if (__strncpy_chk (buf, src, 16, sizeof buf) != buf) return 1; n++;
  if (__strncat_chk (buf, "jkl", 3, sizeof buf) != buf) return 1; n++;
  if (__sprintf_chk (buf, 0, sizeof buf, "%d", 42) <= 0) return 1; n++;
  if (__snprintf_chk (buf, sizeof buf, 0, sizeof buf, "%s", "ok") <= 0) return 1; n++;
  if (vs_helper (buf, sizeof buf, 0, 7) <= 0) return 1; n++;
  if (vs_helper (buf, sizeof buf, 1, 8) <= 0) return 1; n++;
  if (__gets_chk (buf, sizeof buf) != NULL) return 1;   /* stdin at EOF: NULL, no abort */
  n++;

  /* failure paths, real abort semantics, in forked children */
  if (!dies (__chk_fail)) { fprintf (stderr, "chk_fail did not die\n"); return 1; }
  n++;
  if (!dies (__stack_chk_fail)) { fprintf (stderr, "stack_chk_fail did not die\n"); return 1; }
  n++;

  if (anchor == NULL) return 1;
  printf ("LIBSSP SMOKE OK %d\n", n);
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

    # generated header stand-in: ssp/ssp.h from ssp/ssp.h.in (configure single
    # substitution @ssp_have_usable_vsnprintf@ -> define)
    os.makedirs(os.path.join(work, "ssp"))
    hin = open(os.path.join(groot_src, "libssp", "ssp", "ssp.h.in")).read()
    open(os.path.join(work, "ssp", "ssp.h"), "w").write(
        hin.replace("@ssp_have_usable_vsnprintf@", "define"))

    inc = [work, os.path.join(groot_src, "libssp")]

    unit_arcs = {}
    ntu = 0
    for name, _desc, _deps, tus in P["units"]:
        adir = os.path.join(work, "a-" + name)
        os.makedirs(adir)
        objs = []
        for tu in tus:
            src = os.path.join(groot_src, "libssp", tu)
            obj = os.path.join(adir, tu.replace(".c", ".o"))
            cmd = ["gcc", "-c", "-O1", "-std=gnu99", "-DHAVE_CONFIG_H",
                   "-DHAVE_HIDDEN_VISIBILITY"]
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
        arc = os.path.join(work, "libssp-%s.a" % name)
        run(["ar", "rcs", arc] + objs)
        unit_arcs[name] = arc
        print("unit", name, "(%d TU)" % len(tus))

    # thin assembly over the libssp.la source set (nonshared entry stays its own product)
    merge = os.path.join(work, "merge")
    os.makedirs(merge)
    flat = []
    idx = 0
    for name, _d, _dep, _t in P["units"]:
        if name in NONASSEMBLED:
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
    libssp_a = os.path.join(work, "libssp.a")
    run(["ar", "rcs", libssp_a] + flat)
    print("assembled", libssp_a, os.path.getsize(libssp_a), "bytes,", len(flat), "objects")
    print("nonshared product = %s (libssp_nonshared.la source set)"
          % os.path.basename(unit_arcs["ssp-local"]))

    smoke = os.path.join(work, "smoke.c")
    open(smoke, "w").write(SMOKE_C)
    so = os.path.join(work, "smoke.o")
    cmd = ["gcc", "-O1", "-std=gnu99", "-DHAVE_CONFIG_H"]
    for d in inc:
        cmd += ["-I", d]
    cmd += ["-c", smoke, "-o", so]
    r = run(cmd)
    if r.returncode != 0:
        print("FAIL compile smoke")
        print(r.stderr[:3000])
        return 1
    exe = os.path.join(work, "smoke")
    r = run(["gcc", "-o", exe, so, libssp_a, unit_arcs["ssp-local"]])
    if r.returncode != 0:
        print("FAIL link smoke")
        print(r.stderr[:3000])
        return 1
    r = run([exe], cwd=work, input="")
    if r.returncode != 0 or "LIBSSP SMOKE OK" not in r.stdout:
        print("FAIL run smoke")
        print(r.stdout[-1500:], r.stderr[-1500:])
        return 1
    print("smoke:", r.stdout.strip().splitlines()[-1])
    print("PROOF OK: %d units (%d TUs) compile, assemble, link and run" % (len(unit_arcs), ntu))
    return 0


if __name__ == "__main__":
    sys.exit(main())
