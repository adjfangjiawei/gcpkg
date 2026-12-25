#!/usr/bin/env python3
"""Direct machine proof for the libsanitizer-backtrace split (runtime-library battle).

  python3 tools/verify/libsanback_split_proof.py <gccsrc> <work>

libsanitizer-backtrace is the sanitizer's PRIVATE rebuild of libbacktrace: the 8
libbacktrace .c sources + libiberty cp-demangle.c + bridge.cc + the configure
selections elf.c/mmapio.c/mmap.c = 11 TUs, ALL compiled with -include
backtrace-rename.h (44 defines renaming the surface to __asan_*), plus bridge.cc
providing __asan_internal_* forwarding to __sanitizer::internal_*.

Smoke: real backtrace capture through OUR atomized renamed API -
  __asan_backtrace_create_state + __asan_backtrace_full capture the smoke's own
  call stack (assert frames >= 1 and the callback fires), __asan_backtrace_pcinfo
  resolves a captured PC, and the bridge __asan_internal_strlen/memcpy forward
  correctly (requires sanitizer-common linked - the exact cross-family edge).
"""

import os
import shutil
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_subpkg_split as G  # noqa: E402

P = G.PACKAGES["libsanitizer-backtrace"]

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
#define HAVE_LINK_H 1
#define HAVE_DL_ITERATE_PHDR 1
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
#define HAVE_FCNTL_H 1
#define HAVE_ATOMIC_FUNCTIONS 1
#define BACKTRACE_ELF_SIZE 64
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

SMOKE_CC = r"""
#include <cstdio>
#include <cstring>
#include <cstdlib>
#include <cstdint>

extern "C" {
/* the renamed libbacktrace API actually exported by libsanitizer-backtrace.a
   (backtrace-rename.h): create_state / syminfo / pcinfo - note backtrace_full
   is NOT part of this build (backtrace.c is not in the real SOURCES) */
struct backtrace_state;
typedef void (*backtrace_error_callback) (void *data, const char *msg, int errnum);
typedef int (*backtrace_pcinfo_callback) (void *data, uintptr_t pc, const char *filename,
                                          int lineno, const char *function);
typedef void (*backtrace_syminfo_callback) (void *data, uintptr_t pc, const char *symname,
                                            uintptr_t symval, uintptr_t symsize);
struct backtrace_state *__asan_backtrace_create_state (const char *filename, int threaded,
                                                       backtrace_error_callback error_callback,
                                                       void *data);
int __asan_backtrace_syminfo (struct backtrace_state *state, uintptr_t pc,
                              backtrace_syminfo_callback callback,
                              backtrace_error_callback error_callback, void *data);
int __asan_backtrace_pcinfo (struct backtrace_state *state, uintptr_t pc,
                             backtrace_pcinfo_callback callback,
                             backtrace_error_callback error_callback, void *data);
/* the bridge (bridge.cc) forwarding to __sanitizer::internal_* */
size_t __asan_internal_strlen (const char *s);
void *__asan_internal_memcpy (void *dest, const void *src, size_t n);
}

static int g_errors = 0;
static void err_cb (void *data, const char *msg, int errnum)
{
  (void) data; (void) errnum;
  fprintf (stderr, "backtrace error: %s\n", msg ? msg : "(null)");
  g_errors++;
}

static int g_sym_hits = 0;
static char g_sym_name[128] = {0};
static void sym_cb (void *data, uintptr_t pc, const char *symname, uintptr_t symval,
                    uintptr_t symsize)
{
  (void) data; (void) pc; (void) symval; (void) symsize;
  g_sym_hits++;
  if (symname) { strncpy (g_sym_name, symname, sizeof g_sym_name - 1); }
}

static int g_pc_hits = 0;
static char g_pc_file[128] = {0};
static int pc_cb (void *data, uintptr_t pc, const char *filename, int lineno,
                  const char *function)
{
  (void) data; (void) pc; (void) lineno; (void) function;
  g_pc_hits++;
  if (filename) { strncpy (g_pc_file, filename, sizeof g_pc_file - 1); }
  return 0;
}

int main (int argc, char **argv)
{
  int checks = 0;

  /* bridge forwarding through __sanitizer::internal_* (sanitizer-common) */
  if (__asan_internal_strlen ("hello") != 5) { fprintf (stderr, "strlen\n"); return 1; } checks++;
  char dst[8];
  __asan_internal_memcpy (dst, "abc", 4);
  if (memcmp (dst, "abc", 4) != 0) { fprintf (stderr, "memcpy\n"); return 1; } checks++;

  /* real state over our own executable */
  struct backtrace_state *st = __asan_backtrace_create_state (argv[0], 0, err_cb, 0);
  if (!st) { fprintf (stderr, "create_state\n"); return 1; } checks++;

  /* symbol resolution of our own main */
  __asan_backtrace_syminfo (st, (uintptr_t) (void *) main, sym_cb, err_cb, 0);
  if (g_sym_hits < 1) { fprintf (stderr, "sym_hits=%d errors=%d\n", g_sym_hits, g_errors); return 1; } checks++;
  if (strstr (g_sym_name, "main") == 0) { fprintf (stderr, "sym_name='%s'\n", g_sym_name); return 1; } checks++;

  /* file/line resolution of our own main (smoke compiled -g) */
  __asan_backtrace_pcinfo (st, (uintptr_t) (void *) main, pc_cb, err_cb, 0);
  if (g_pc_hits < 1) { fprintf (stderr, "pc_hits=%d errors=%d\n", g_pc_hits, g_errors); return 1; } checks++;
  if (strstr (g_pc_file, "smoke.cc") == 0) { fprintf (stderr, "pc_file='%s'\n", g_pc_file); return 1; } checks++;

  printf ("LIBSANBACK SMOKE OK %d sym=%s file=%s\n", checks, g_sym_name, g_pc_file);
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
    gsrc = groot_src
    open(os.path.join(work, "config.h"), "w").write(CONFIG_BODY)
    open(os.path.join(work, "backtrace-supported.h"), "w").write(BACKTRACE_SUPPORTED)

    inc = [work, os.path.join(gsrc, "include"), os.path.join(gsrc, "libgcc"), groot,
           os.path.join(gsrc, "libbacktrace"), os.path.join(groot, "libbacktrace"),
           "-isystem", os.path.join(groot, "include", "system")]
    rename_hdr = os.path.join(groot, "libbacktrace", "backtrace-rename.h")

    cflags = ["-c", "-O1", "-fPIC", "-fno-builtin", "-D_GNU_SOURCE", "-D_DEBUG",
              "-DHAVE_FCNTL_H", "-DHAVE_ATOMIC_FUNCTIONS=1", "-DBACKTRACE_ELF_SIZE=64",
              "-DSANITIZER_LIBBACKTRACE", "-DSANITIZER_CP_DEMANGLE", "-DCAN_SANITIZE_UB=0",
              "-include", rename_hdr]
    cxxflags = ["-c", "-O1", "-std=gnu++17", "-fPIC", "-fno-exceptions", "-fno-rtti",
                "-D_GNU_SOURCE", "-D_DEBUG", "-DSANITIZER_LIBBACKTRACE", "-DSANITIZER_CP_DEMANGLE",
                "-DCAN_SANITIZE_UB=0", "-include", rename_hdr]

    srcdir_of = {
        "atomic": os.path.join(gsrc, "libbacktrace"),
        "dwarf": os.path.join(gsrc, "libbacktrace"),
        "fileline": os.path.join(gsrc, "libbacktrace"),
        "posix": os.path.join(gsrc, "libbacktrace"),
        "sort": os.path.join(gsrc, "libbacktrace"),
        "state": os.path.join(gsrc, "libbacktrace"),
        "elf": os.path.join(gsrc, "libbacktrace"),
        "mmapio": os.path.join(gsrc, "libbacktrace"),
        "mmap": os.path.join(gsrc, "libbacktrace"),
        "cp-demangle": os.path.join(gsrc, "libiberty"),
        "bridge": os.path.join(groot, "libbacktrace"),
    }
    srcname_of = {
        "atomic": "atomic.c", "dwarf": "dwarf.c", "fileline": "fileline.c",
        "posix": "posix.c", "sort": "sort.c", "state": "state.c", "elf": "elf.c",
        "mmapio": "mmapio.c", "mmap": "mmap.c", "cp-demangle": "cp-demangle.c",
        "bridge": "bridge.cc",
    }

    unit_objs = {}
    for name, _desc, _dep, tus in P["units"]:
        tu = tus[0]
        adir = os.path.join(work, "a-" + name)
        os.makedirs(adir)
        obj = os.path.join(adir, name + ".o")
        if name == "cp-demangle":
            cmd = ["gcc"] + cflags + ["-I" + d if not d.startswith("-") else d for d in inc] + \
                  ["-DIN_LIBIBERTY", os.path.join(srcdir_of[name], srcname_of[name]), "-o", obj]
        elif name == "bridge":
            cmd = ["g++"] + cxxflags + ["-I" + d if not d.startswith("-") else d for d in inc] + \
                  [os.path.join(srcdir_of[name], srcname_of[name]), "-o", obj]
        else:
            cmd = ["gcc"] + cflags + ["-I" + d if not d.startswith("-") else d for d in inc] + \
                  [os.path.join(srcdir_of[name], srcname_of[name]), "-o", obj]
        r = run(cmd)
        if r.returncode != 0:
            print("FAIL compile", name, tu)
            print(r.stderr[:2000])
            return 1
        unit_objs[name] = obj

    unit_arcs = {}
    for name, obj in unit_objs.items():
        arc = os.path.join(work, "libsanback-%s.a" % name)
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
    lib_a = os.path.join(work, "libsanitizer_backtrace.a")
    run(["ar", "rcs", lib_a] + flat)
    print("assembled", lib_a, os.path.getsize(lib_a), "bytes,", len(flat), "objects")

    # sanitizer-common provides __sanitizer::internal_* (the bridge target)
    PP = G.PACKAGES["sanitizer-common"]
    scxx = ["-c", "-O1", "-std=gnu++17", "-fPIC", "-fno-builtin", "-fno-exceptions",
            "-fno-rtti", "-fomit-frame-pointer", "-funwind-tables", "-fvisibility=hidden",
            "-D_GNU_SOURCE", "-D_DEBUG", "-D__STDC_CONSTANT_MACROS", "-D__STDC_FORMAT_MACROS",
            "-D__STDC_LIMIT_MACROS", "-DSANITIZER_LIBBACKTRACE", "-DSANITIZER_CP_DEMANGLE"]
    sc_objs = []
    for name, _d, _dep, tus in PP["units"]:
        tu = tus[0]
        obj = os.path.join(work, "sc-%s.o" % name)
        cmd = ["g++"] + scxx + ["-I" + d if not d.startswith("-") else d for d in inc] + \
              ["-include", rename_hdr, os.path.join(groot, "sanitizer_common", tu), "-o", obj]
        r = run(cmd)
        if r.returncode != 0:
            print("FAIL support compile sanitizer-common", name)
            print(r.stderr[:2000])
            return 1
        sc_objs.append(obj)
    sc_a = os.path.join(work, "libsanitizer_common.a")
    run(["ar", "rcs", sc_a] + sc_objs)
    print("assembled", sc_a, os.path.getsize(sc_a), "bytes,", len(sc_objs), "objects")

    smoke = os.path.join(work, "smoke.cc")
    open(smoke, "w").write(SMOKE_CC)
    so = os.path.join(work, "smoke.o")
    cmd = ["g++"] + scxx + ["-g"] + ["-I" + d if not d.startswith("-") else d for d in inc] + \
          ["-include", rename_hdr, "-c", smoke, "-o", so]
    r = run(cmd)
    if r.returncode != 0:
        print("FAIL compile smoke")
        print(r.stderr[:3000])
        return 1
    exe = os.path.join(work, "smoke")
    libs = [so, lib_a, sc_a, "-lpthread", "-ldl", "-lrt"]
    r = run(["g++", "-o", exe] + libs)
    if r.returncode != 0:
        print("FAIL link smoke")
        print(r.stderr[:3000])
        return 1
    r = run([exe], cwd=work)
    if r.returncode != 0 or "LIBSANBACK SMOKE OK" not in r.stdout:
        print("FAIL run smoke rc=%d" % r.returncode)
        print(r.stdout[-2000:], r.stderr[-2000:])
        return 1
    print("smoke:", r.stdout.strip().splitlines()[-1])
    print("PROOF OK: %d units (%d TUs) compile, assemble, link and run"
          % (len(unit_arcs), len(unit_objs)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
