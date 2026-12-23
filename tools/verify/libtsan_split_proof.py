#!/usr/bin/env python3
"""Direct machine proof for the libtsan thread-sanitizer split (runtime-library battle).

  python3 tools/verify/libtsan_split_proof.py <gccsrc> <work>

Compile all 35 tsan TUs (33 .cpp + tsan_preinit.cpp + tsan_rtl_amd64.S) with the
real flags. Assemble -> libtsan.a plus the LIBADD face (sanitizer-common +
interception archives).

Smoke: two real programs compiled -fsanitize=thread, linked against OUR
assembled runtime:
  race.c   - two threads write the same global without synchronization -> the
             runtime must report "WARNING: ThreadSanitizer: data race" and exit
             with the TSan race exit code (66)
  clean.c  - same structure but properly mutex-protected -> exit 0, no report
"""

import os
import shutil
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_subpkg_split as G  # noqa: E402

P = G.PACKAGES["libtsan"]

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
#define HAVE_PTHREAD_AFFINITY_NP 1
#define HAVE_GETPAGESIZE 1
#define HAVE_SHM_OPEN 1
#define HAVE_SHM_DESTROY 1
#define HAVE_SYSCONF 1
#define HAVE_GETAUXVAL 1
#define HAVE_ELF_H 1
#define HAVE_LINK_H 1
#define HAVE_SYS_LINK_H 1
#define HAVE_SYS_MMAN_H 1
#define HAVE_SYS_SYSCALL_H 1
#define HAVE_SYS_TIME_H 1
#define HAVE_SYS_UCONTEXT_H 1
#define HAVE_SYS_PTRACE_H 1
#define HAVE_SYS_PERSONALITY_H 1
#define HAVE_SYS_EPOLL_H 1
#define HAVE_SYS_EVENTFD_H 1
#define HAVE_SYS_TIMES_H 1
#define HAVE_SYS_PRCTL_H 1
#define HAVE_SYS_IOCTL_H 1
#define HAVE_SYS_UTSNAME_H 1
#define HAVE_LINUX_FIEMAP_H 1
#define HAVE_LINUX_KCOV_H 1
#define HAVE_LINUX_PERF_EVENT_H 1
#define HAVE_LINUX_NBD_H 1
#define HAVE_LINUX_MAGIC_H 1
#define HAVE_LINUX_MEMFD_H 1
#define HAVE_LINUX_MOUNT_H 1
#define HAVE_LINUX_FS_H 1
#define HAVE_FUTEX 1
#define SANITIZER_LIBBACKTRACE 1
#define SANITIZER_CP_DEMANGLE 1
#define SANITIZER_CAN_USE_ALLOCATOR64 1
#define _GNU_SOURCE 1
#define _DEBUG 1
#define __STDC_CONSTANT_MACROS 1
#define __STDC_FORMAT_MACROS 1
#define __STDC_LIMIT_MACROS 1
#define CAN_SANITIZE_UB 0
#endif
"""

BACKTRACE_SUPPORTED = """\
#define BACKTRACE_SUPPORTED 1
#define BACKTRACE_USES_MALLOC 1
#define BACKTRACE_SUPPORTS_THREADS 1
#define BACKTRACE_SUPPORTS_DATA 1
"""

RACE_C = r"""
#include <pthread.h>
#include <stdio.h>

static int g = 0;

static void *thr (void *arg)
{
  (void) arg;
  g = 1;               /* unsynchronized write - the data race */
  return 0;
}

int main (void)
{
  pthread_t t;
  if (pthread_create (&t, 0, thr, 0) != 0) return 3;
  g = 2;               /* unsynchronized write - the other half */
  pthread_join (t, 0);
  printf ("done %d\n", g);
  return 0;
}
"""

CLEAN_C = r"""
#include <pthread.h>
#include <stdio.h>

static int g = 0;
static pthread_mutex_t m = PTHREAD_MUTEX_INITIALIZER;

static void *thr (void *arg)
{
  (void) arg;
  pthread_mutex_lock (&m);
  g = 1;
  pthread_mutex_unlock (&m);
  return 0;
}

int main (void)
{
  pthread_t t;
  if (pthread_create (&t, 0, thr, 0) != 0) return 3;
  pthread_mutex_lock (&m);
  g = 2;
  pthread_mutex_unlock (&m);
  pthread_join (t, 0);
  printf ("done %d\n", g);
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
                "-DCAN_SANITIZE_UB=0"]

    unit_objs = {}
    for name, _desc, _dep, tus in P["units"]:
        tu = tus[0]
        adir = os.path.join(work, "a-" + name)
        os.makedirs(adir)
        obj = os.path.join(adir, name + ".o")
        if tu.endswith(".S"):
            cmd = ["gcc", "-c", "-O1"] + ["-I" + d if not d.startswith("-") else d for d in inc] + \
                  [os.path.join(groot, "tsan", tu), "-o", obj]
        else:
            cmd = ["g++"] + cxxflags + ["-I" + d if not d.startswith("-") else d for d in inc] + \
                  ["-include", rename_hdr, os.path.join(groot, "tsan", tu), "-o", obj]
        r = run(cmd)
        if r.returncode != 0:
            print("FAIL compile", name, tu)
            print(r.stderr[:2000])
            return 1
        unit_objs[name] = obj

    unit_arcs = {}
    for name, obj in unit_objs.items():
        arc = os.path.join(work, "libtsan-%s.a" % name)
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
    lib_a = os.path.join(work, "libtsan.a")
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

    checks = 0
    for name, src, expect_race in (("race", RACE_C, True), ("clean", CLEAN_C, False)):
        csrc = os.path.join(work, name + ".c")
        open(csrc, "w").write(src)
        co = os.path.join(work, name + ".o")
        r = run(["gcc", "-O1", "-fsanitize=thread", "-g", "-c", csrc, "-o", co])
        if r.returncode != 0:
            print("FAIL compile", name)
            print(r.stderr[:2000])
            return 1
        exe = os.path.join(work, name)
        libs = [co, lib_a, supp["sanitizer-common"], supp["sanitizer-interception"],
                "-lpthread", "-ldl", "-lrt", "-lm"]
        r = run(["gcc", "-o", exe] + libs)
        if r.returncode != 0:
            print("FAIL link", name)
            print(r.stderr[:3000])
            return 1
        env = dict(os.environ)
        env["TSAN_OPTIONS"] = "exitcode=66"
        r = subprocess.run([exe], capture_output=True, text=True, cwd=work, env=env, timeout=120)
        if expect_race:
            if "data race" not in r.stderr:
                print("FAIL race not reported")
                print(r.stdout[-1500:], r.stderr[-2000:])
                return 1
            if r.returncode != 66:
                print("FAIL race exit code: %d (want 66)" % r.returncode)
                print(r.stderr[-1500:])
                return 1
            print("race: reported + exit 66")
        else:
            if "data race" in r.stderr or r.returncode != 0:
                print("FAIL clean program rc=%d" % r.returncode)
                print(r.stdout[-1500:], r.stderr[-2000:])
                return 1
            print("clean: no report + exit 0")
        checks += 1

    print("smoke: TSAN SMOKE OK %d" % checks)
    print("PROOF OK: %d units (%d TUs) compile, assemble, link and run"
          % (len(unit_arcs), len(unit_objs)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
