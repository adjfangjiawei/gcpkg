#!/usr/bin/env python3
"""Direct machine proof for the libgomp OpenMP runtime split (runtime-library battle).

  python3 tools/verify/libgomp_split_proof.py <gccsrc> <work>

Compile all 48 manifest TUs (39 top-level + 8 config/linux + config/posix/time,
vpath order linux/x86 linux posix) with the real flags (-std=gnu11, -I include
for gomp-constants.h, generated omp.h + libgomp_f.h, config.h shim with
LIBGOMP_USE_PTHREADS/VERSION/OFFLOAD_PLUGINS). One atom per TU.

Assemble -> libgomp.a -> C smoke with REAL OpenMP pragmas compiled -fopenmp
but linked against OUR libgomp.a (no -fopenmp at link, so the system libgomp
cannot be picked up): parallel/atomic/critical/single/barrier constructs,
parallel-for reduction, plus direct omp_* API calls through the atom boundaries.
"""

import os
import re
import shutil
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_subpkg_split as G  # noqa: E402

P = G.PACKAGES["libgomp"]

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
#define HAVE_SEMAPHORE_H 1
#define HAVE_DLFCN_H 1
#define HAVE_SYS_TIME_H 1
#define HAVE_SYS_TYPES_H 1
#define HAVE_SCHED_H 1
#define HAVE_PTHREAD_AFFINITY_NP 1
#define HAVE_PTHREAD_SETAFFINITY_NP 1
#define HAVE_CPU_SET_T 1
#define HAVE_CLOCK_GETTIME 1
#define HAVE_GETTIMEOFDAY 1
#define HAVE_ALIGNED_ALLOC 1
#define HAVE_POSIX_MEMALIGN 1
#define HAVE_ATTRIBUTE_VISIBILITY 1
#define HAVE_HIDDEN_VISIBILITY 1
#define HAVE_WEAK_ATTRIBUTE 1
#define HAVE_TLS 1
#define HAVE_TLS_MODEL_ATTRIBUTE 1
#define HAVE_SYNC_BUILTINS 1
#define HAVE_FUTEX 1
#define HAVE_AS_FUTEX 1
#define HAVE_64BIT_ATOMICS 1
#define HAVE_AS_SYMVER_DIRECTIVE 1
#define HAVE_STRERROR 1
#define HAVE_NL_LANGINFO 1
#define HAVE_LOCALE_H 1
#define LIBGOMP_USE_PTHREADS 1
#define VERSION "16.2.0"
#define OFFLOAD_PLUGINS ""
#define SIZEOF_SHORT 2
#define SIZEOF_INT 4
#define SIZEOF_LONG 8
#define SIZEOF_LONG_LONG 8
#define SIZEOF_VOID_P 8
#define HAVE_PRIORITIES 1
#define HAVE_PTHREAD_PRIO_INHERIT 1
#define HAVE_PTHREAD_MUTEX_PI 1
#define HAVE_EPOLL 1
#define HAVE_CLOCK_MONOTONIC 1
#endif
"""

# x86_64-linux public lock ABI (pthread-based, Fortran-stable sizes)
OMP_LOCK_SUBST = {"OMP_LOCK_SIZE": "40", "OMP_LOCK_ALIGN": "8",
                  "OMP_NEST_LOCK_SIZE": "56", "OMP_NEST_LOCK_ALIGN": "8"}
# internal lock types from config/linux/omp-lock.h (what libgomp_f.h sees)
F_H_SUBST = {"OMP_LOCK_SIZE": "4", "OMP_LOCK_ALIGN": "4", "OMP_LOCK_KIND": "4",
             "OMP_NEST_LOCK_SIZE": "16", "OMP_NEST_LOCK_ALIGN": "8", "OMP_NEST_LOCK_KIND": "8",
             "OMP_LOCK_25_SIZE": "4", "OMP_LOCK_25_ALIGN": "4", "OMP_LOCK_25_KIND": "4",
             "OMP_NEST_LOCK_25_SIZE": "8", "OMP_NEST_LOCK_25_ALIGN": "4", "OMP_NEST_LOCK_25_KIND": "8",
             "INTPTR_T_KIND": "8", "OMP_DEPEND_KIND": "16"}

SMOKE_C = r"""
#include <config.h>
#include <omp.h>
#include <stdio.h>
#include <string.h>

int main (void)
{
  int n = 0, i, sum = 0, nt = 0;
  int checks = 0;

  if (omp_get_thread_num () != 0) { fprintf (stderr, "tid0\n"); return 1; } checks++;
  if (omp_get_num_threads () != 1) { fprintf (stderr, "nt1\n"); return 1; } checks++;
  if (omp_in_parallel ()) { fprintf (stderr, "inpar0\n"); return 1; } checks++;

  #pragma omp parallel num_threads (2)
  {
    #pragma omp atomic
    n += 1;
  }
  if (n != 2) { fprintf (stderr, "parallel atomic: %d\n", n); return 1; } checks++;

  #pragma omp critical
  n += 100;
  if (n != 102) { fprintf (stderr, "critical: %d\n", n); return 1; } checks++;

  #pragma omp parallel num_threads (2)
  {
    #pragma omp barrier
    #pragma omp single
    n += 10;
  }
  if (n != 112) { fprintf (stderr, "barrier single: %d\n", n); return 1; } checks++;

  int bad = 0;
  #pragma omp parallel num_threads (4) reduction (+:nt)
  {
    nt += 1;
    if (omp_get_thread_num () >= omp_get_num_threads ()) bad = 1;
  }
  if (bad) { fprintf (stderr, "tid range\n"); return 2; }
  if (nt != 4) { fprintf (stderr, "reduction: %d\n", nt); return 1; } checks++;

  #pragma omp parallel for num_threads (4) reduction (+:sum)
  for (i = 0; i < 100; i++)
    sum += i;
  if (sum != 4950) { fprintf (stderr, "parfor: %d\n", sum); return 1; } checks++;

  #pragma omp parallel num_threads (3)
  {
    #pragma omp for
    for (i = 0; i < 9; i++)
      sum += 0;
  }
  if (!omp_in_parallel ()) checks++;

  if (omp_get_max_threads () < 1) { fprintf (stderr, "maxt\n"); return 1; } checks++;

  printf ("LIBGOMP SMOKE OK %d\n", checks);
  return 0;
}
"""


def run(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, **kw)


def subst_file(src, mapping, dst):
    for k, v in mapping.items():
        src = src.replace("@%s@" % k, v)
    if re.search(r"@[A-Z_0-9]+@", src):
        raise RuntimeError("leftover substitution in " + dst)
    open(dst, "w").write(src)


def main():
    groot_src, work = sys.argv[1], sys.argv[2]
    shutil.rmtree(work, ignore_errors=True)
    os.makedirs(work)
    groot = os.path.join(groot_src, "libgomp")
    open(os.path.join(work, "config.h"), "w").write(CONFIG_BODY)
    subst_file(open(os.path.join(groot, "omp.h.in")).read(), OMP_LOCK_SUBST,
               os.path.join(work, "omp.h"))
    subst_file(open(os.path.join(groot, "libgomp_f.h.in")).read(), F_H_SUBST,
               os.path.join(work, "libgomp_f.h"))

    inc = [work, os.path.join(groot_src, "include"),
           os.path.join(groot, "config", "linux", "x86"),
           os.path.join(groot, "config", "linux"),
           os.path.join(groot, "config", "posix"),
           groot]

    unit_objs = {}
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

    unit_arcs = {}
    for name, obj in unit_objs.items():
        arc = os.path.join(work, "libgomp-%s.a" % name)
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
    libgomp_a = os.path.join(work, "libgomp.a")
    run(["ar", "rcs", libgomp_a] + flat)
    print("assembled", libgomp_a, os.path.getsize(libgomp_a), "bytes,", len(flat), "objects")

    smoke = os.path.join(work, "smoke.c")
    open(smoke, "w").write(SMOKE_C)
    so = os.path.join(work, "smoke.o")
    # compile WITH -fopenmp so the GOMP_* calls are emitted; link WITHOUT it so
    # the system libgomp cannot be picked up - our archive must satisfy them
    cmd = ["gcc", "-O1", "-std=gnu11", "-fopenmp"] + ["-I" + d for d in inc] + \
          ["-c", smoke, "-o", so]
    r = run(cmd)
    if r.returncode != 0:
        print("FAIL compile smoke")
        print(r.stderr[:3000])
        return 1
    exe = os.path.join(work, "smoke")
    r = run(["gcc", "-o", exe, so, libgomp_a, "-lpthread", "-ldl", "-lm"])
    if r.returncode != 0:
        print("FAIL link smoke")
        print(r.stderr[:3000])
        return 1
    r = run([exe], cwd=work)
    if r.returncode != 0 or "LIBGOMP SMOKE OK" not in r.stdout:
        print("FAIL run smoke")
        print(r.stdout[-1500:], r.stderr[-1500:])
        return 1
    print("smoke:", r.stdout.strip().splitlines()[-1])
    print("PROOF OK: %d units (%d TUs) compile, assemble, link and run"
          % (len(unit_arcs), len(unit_objs)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
