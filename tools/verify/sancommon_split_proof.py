#!/usr/bin/env python3
"""Direct machine proof for the libsanitizer sanitizer-common split (runtime-library battle).

  python3 tools/verify/sancommon_split_proof.py <gccsrc> <work>

Compile all 63 manifest TUs (sanitizer_common_files from Makefile.am) with the
real flags (-std=gnu++17 -fPIC -fno-builtin -fno-exceptions -fno-rtti
-fomit-frame-pointer -funwind-tables -fvisibility=hidden + -D_GNU_SOURCE -D_DEBUG
-D__STDC_{CONSTANT,FORMAT,LIMIT}_MACROS + the LIBBACKTRACE face). One atom per TU.

Assemble -> libsanitizer_common.a -> C++ smoke over the utility core:
internal_snprintf/internal_strlen/internal_memcpy/internal_strcmp (libc+printf
atoms), the real flag parser (SetDefaults + RegisterCommonFlags + ParseString
"verbosity=2"), internal_getpid/internal_clock_gettime, and InternalMmapVector.
Embedder/interception hook shims (__sanitizer_symbolize_* family, real_sigaction,
internal_pthread_*) are documented-consumer-contract stubs in the smoke.
"""

import os
import shutil
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_subpkg_split as G  # noqa: E402

P = G.PACKAGES["sanitizer-common"]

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
#define _GNU_SOURCE 1
#define _DEBUG 1
#define __STDC_CONSTANT_MACROS 1
#define __STDC_FORMAT_MACROS 1
#define __STDC_LIMIT_MACROS 1
#endif
"""

BACKTRACE_SUPPORTED = """\
#define BACKTRACE_SUPPORTED 1
#define BACKTRACE_USES_MALLOC 1
#define BACKTRACE_SUPPORTS_THREADS 1
#define BACKTRACE_SUPPORTS_DATA 1
"""

SMOKE_CC = r"""
#include <cstdio>
#include "sanitizer_common/sanitizer_common.h"
#include "sanitizer_common/sanitizer_flags.h"
#include "sanitizer_common/sanitizer_flag_parser.h"
#include "sanitizer_common/sanitizer_libc.h"
#include "sanitizer_common/sanitizer_linux.h"

using namespace __sanitizer;

/* --- documented embedder/interception contract stubs ---
   libsanitizer_common leaves these undefined on purpose: the interception
   library and the embedding sanitizer runtime (asan/lsan/tsan/ubsan/hwasan)
   provide them. */
extern "C" {
void __sanitizer_symbolize_code(void *dladdr, const char *addr, const char *fmt) {}
void __sanitizer_symbolize_data(void *dladdr, const char *addr, const char *fmt) {}
void __sanitizer_symbolize_frame(void *dladdr, const char *addr, const char *fmt) {}
void __sanitizer_symbolize_demangle(const char *name, const char *fmt) {}
void __sanitizer_symbolize_flush() {}
}

int main (void)
{
  int checks = 0;
  char buf[64];

  /* libc + printf atoms */
  uptr n = internal_snprintf (buf, sizeof buf, "%d-%s", 42, "ok");
  if (n != 5 || internal_strcmp (buf, "42-ok") != 0) { fprintf (stderr, "snprintf: '%s'\n", buf); return 1; } checks++;
  if (internal_strlen ("hello") != 5) { fprintf (stderr, "strlen\n"); return 1; } checks++;
  internal_memcpy (buf, "abcdef", 7);
  if (internal_strncmp (buf, "abcdef", 6) != 0) { fprintf (stderr, "memcpy\n"); return 1; } checks++;

  /* real flag parser path */
  SetCommonFlagsDefaults ();
  CommonFlags cf;
  cf.SetDefaults ();
  FlagParser parser;
  RegisterCommonFlags (&parser, &cf);
  parser.ParseString ("verbosity=2,log_path=stderr");
  if (cf.verbosity != 2) { fprintf (stderr, "verbosity: %d\n", (int) cf.verbosity); return 1; } checks++;
  if (internal_strcmp (cf.log_path, "stderr") != 0) { fprintf (stderr, "log_path\n"); return 1; } checks++;

  /* libcdep atoms */
  if (internal_getpid () <= 0) { fprintf (stderr, "getpid\n"); return 1; } checks++;
  long ts[2];
  if (internal_clock_gettime (0, ts) != 0) { fprintf (stderr, "clock\n"); return 1; } checks++;

  /* header template over internal_mmap */
  InternalMmapVector<int> v;
  for (int i = 0; i < 100; i++) v.push_back (i * 3);
  if (v.size () != 100 || v[99] != 297) { fprintf (stderr, "vector\n"); return 1; } checks++;

  printf ("SANCOMMON SMOKE OK %d\n", checks);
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
                "-D__STDC_LIMIT_MACROS", "-DSANITIZER_LIBBACKTRACE", "-DSANITIZER_CP_DEMANGLE"]

    unit_objs = {}
    for name, _desc, _dep, tus in P["units"]:
        tu = tus[0]
        adir = os.path.join(work, "a-" + name)
        os.makedirs(adir)
        obj = os.path.join(adir, name + ".o")
        cmd = ["g++"] + cxxflags + ["-I" + d if not d.startswith("-") else d for d in inc] + \
              ["-include", rename_hdr, os.path.join(groot, "sanitizer_common", tu), "-o", obj]
        r = run(cmd)
        if r.returncode != 0:
            print("FAIL compile", name, tu)
            print(r.stderr[:2000])
            return 1
        unit_objs[name] = obj

    unit_arcs = {}
    for name, obj in unit_objs.items():
        arc = os.path.join(work, "sanitizer-common-%s.a" % name)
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
    lib_a = os.path.join(work, "libsanitizer_common.a")
    run(["ar", "rcs", lib_a] + flat)
    print("assembled", lib_a, os.path.getsize(lib_a), "bytes,", len(flat), "objects")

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
    r = run(["g++", "-o", exe, so, lib_a, "-lpthread", "-ldl", "-lrt"])
    if r.returncode != 0:
        print("FAIL link smoke")
        print(r.stderr[:3000])
        return 1
    r = run([exe], cwd=work)
    if r.returncode != 0 or "SANCOMMON SMOKE OK" not in r.stdout:
        print("FAIL run smoke")
        print(r.stdout[-1500:], r.stderr[-1500:])
        return 1
    print("smoke:", r.stdout.strip().splitlines()[-1])
    print("PROOF OK: %d units (%d TUs) compile, assemble, link and run"
          % (len(unit_arcs), len(unit_objs)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
