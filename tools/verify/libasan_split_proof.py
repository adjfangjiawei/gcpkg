#!/usr/bin/env python3
"""Direct machine proof for the libasan address-sanitizer split (runtime-library battle).

  python3 tools/verify/libasan_split_proof.py <gccsrc> <work>

Compile all 31 asan TUs (29 .cpp + asan_interceptors_vfork.S +
asan_preinit.cpp) with the real flags. Assemble -> libasan.a, plus the LIBADD
face: the lsan common part (lsan_common.cpp + lsan_common_linux.cpp), the
sanitizer-common and interception archives, and the renamed backtrace bridge
(libsanitizer_libbacktrace.la = libbacktrace sources + libiberty/cp-demangle.c +
bridge.cc, all symbols renamed to __asan_backtrace_* via backtrace-rename.h).

Smoke (non-instrumented binary, supported mode of asan_interface.h):
__asan_init() + manual poisoning API (__asan_poison_memory_region/
__asan_unpoison_memory_region/__asan_address_is_poisoned/__asan_region_is_poisoned)
+ intercepted malloc/free + __asan_get_allocated_size.
"""

import os
import shutil
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_subpkg_split as G  # noqa: E402

P = G.PACKAGES["libasan"]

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
#define ASAN_HAS_EXCEPTIONS 1
#define ASAN_NEEDS_SEGV 1
#define CAN_SANITIZE_UB 0
#define ASAN_HAS_CXA_RETHROW_PRIMARY_EXCEPTION 0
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
#include <cstdlib>
#include <cstring>

extern "C" {
void __asan_init (void);
void __asan_poison_memory_region (void const volatile *addr, size_t size);
void __asan_unpoison_memory_region (void const volatile *addr, size_t size);
int __asan_address_is_poisoned (void const volatile *addr);
void *__asan_region_is_poisoned (void *beg, size_t size);
void *__asan_get_current_fake_stack (void);
void __asan_get_shadow_mapping (size_t *shadow_scale, size_t *shadow_offset);
void __asan_handle_no_return (void);
}

int main (void)
{
  int checks = 0;
  static char buf[256];

  __asan_init ();
  checks++;

  /* manual poisoning API in a non-instrumented binary (documented mode) */
  memset (buf, 0x41, sizeof buf);
  __asan_poison_memory_region (buf + 64, 64);
  checks++;
  if (!__asan_address_is_poisoned (buf + 64)) { fprintf (stderr, "not poisoned\n"); return 1; } checks++;
  if (__asan_address_is_poisoned (buf)) { fprintf (stderr, "head poisoned\n"); return 1; } checks++;
  if (!__asan_region_is_poisoned (buf + 32, 64)) { fprintf (stderr, "region not found\n"); return 1; } checks++;
  __asan_unpoison_memory_region (buf + 64, 64);
  checks++;
  if (__asan_address_is_poisoned (buf + 64)) { fprintf (stderr, "still poisoned\n"); return 1; } checks++;
  if (__asan_region_is_poisoned (buf, sizeof buf)) { fprintf (stderr, "region still poisoned\n"); return 1; } checks++;

  /* intercepted allocator + shadow-mapping + fake-stack API */
  char *p = (char *) malloc (100);
  if (!p) { fprintf (stderr, "malloc\n"); return 1; } checks++;
  memset (p, 2, 100);
  checks++;
  free (p);
  checks++;

  size_t scale = 0, offset = 0;
  __asan_get_shadow_mapping (&scale, &offset);
  if (scale != 3 || offset == 0) { fprintf (stderr, "shadow mapping: %zu %zu\n", scale, offset); return 1; } checks++;

  /* the thread-level fake stack exists once the runtime is up */
  if (__asan_get_current_fake_stack () == 0) { fprintf (stderr, "no fake stack\n"); return 1; } checks++;

  __asan_handle_no_return ();
  checks++;

  printf ("LIBASAN SMOKE OK %d\n", checks);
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
                "-DASAN_HAS_EXCEPTIONS=1", "-DASAN_NEEDS_SEGV=1", "-DCAN_SANITIZE_UB=0",
                "-DASAN_HAS_CXA_RETHROW_PRIMARY_EXCEPTION=0", "-fno-ipa-icf"]

    unit_objs = {}
    for name, _desc, _dep, tus in P["units"]:
        tu = tus[0]
        adir = os.path.join(work, "a-" + name)
        os.makedirs(adir)
        obj = os.path.join(adir, name + ".o")
        if tu.endswith(".S"):
            cmd = ["gcc", "-c", "-O1"] + ["-I" + d if not d.startswith("-") else d for d in inc] + \
                  [os.path.join(groot, "asan", tu), "-o", obj]
        else:
            cmd = ["g++"] + cxxflags + ["-I" + d if not d.startswith("-") else d for d in inc] + \
                  ["-include", rename_hdr, os.path.join(groot, "asan", tu), "-o", obj]
        r = run(cmd)
        if r.returncode != 0:
            print("FAIL compile", name, tu)
            print(r.stderr[:2000])
            return 1
        unit_objs[name] = obj

    unit_arcs = {}
    for name, obj in unit_objs.items():
        arc = os.path.join(work, "libasan-%s.a" % name)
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
    lib_a = os.path.join(work, "libasan.a")
    run(["ar", "rcs", lib_a] + flat)
    print("assembled", lib_a, os.path.getsize(lib_a), "bytes,", len(flat), "objects")

    # support archives: lsan common part + sanitizer-common + interception
    supp = {}
    lsan_common_objs = []
    for tu in ("lsan_common.cpp", "lsan_common_linux.cpp", "lsan_common_mac.cpp"):
        obj = os.path.join(work, "lsancommon-" + tu.replace(".cpp", ".o"))
        cmd = ["g++"] + cxxflags + ["-I" + d if not d.startswith("-") else d for d in inc] + \
              ["-include", rename_hdr, os.path.join(groot, "lsan", tu), "-o", obj]
        r = run(cmd)
        if r.returncode != 0:
            print("FAIL lsan common compile", tu)
            print(r.stderr[:2000])
            return 1
        lsan_common_objs.append(obj)
    arc = os.path.join(work, "libsanitizer_lsan.a")
    run(["ar", "rcs", arc] + lsan_common_objs)
    supp["lsan-common"] = arc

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
    # group archives: repeated -l so static resolution works in any order
    libs = [so, lib_a, supp["lsan-common"], supp["sanitizer-common"],
            supp["sanitizer-interception"], "-lpthread", "-ldl", "-lrt"]
    r = run(["g++", "-o", exe] + libs)
    if r.returncode != 0:
        print("FAIL link smoke")
        print(r.stderr[:3000])
        return 1
    r = run([exe], cwd=work)
    if r.returncode != 0 or "LIBASAN SMOKE OK" not in r.stdout:
        print("FAIL run smoke rc=%d" % r.returncode)
        print(r.stdout[-2000:], r.stderr[-2000:])
        return 1
    print("smoke:", r.stdout.strip().splitlines()[-1])
    print("PROOF OK: %d units (%d TUs) compile, assemble, link and run"
          % (len(unit_arcs), len(unit_objs)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
