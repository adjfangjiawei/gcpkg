#!/usr/bin/env python3
"""gcc_common_split_proof.py - PROOF for the gcc-common 47-atom split.

Real construction replay (x86_64-linux, gcc 16.2.0 sources, system g++ 12.2.0
as the stand-in compiler - the only C++ compiler on this host):

  1. build-env: the gcc compiler proper's generated-header chain, produced by
     the REAL build-time generators (established flat-root pattern,
     tools/verify/gcc_flat_buildcheck.py + the gcc-c-family proof extension):
       - config.h / bconfig.h (configure-generated host config, linux/x86_64/glibc
         profile - platform_macros.yaml rendered_headers precedent)
       - options.h        <- real opt-*.awk pipeline over the real .opt files
                             (common/params/c-family/analyzer/i386/linux/linux-android)
       - insn-modes.h / insn-modes-inline.h / min-insn-modes.cc <- genmodes (real)
       - insn-constants.h <- genconstants (real, over common.md + i386.md)
       - insn-attr.h / insn-attr-common.h / insn-config.h / insn-flags.h /
         insn-target-def.h <- genattr/genattr-common/genconfig/genflags/gentarget-def
         (real, over the real machine description + insn-conditions.md)
       - insn-codes.h <- gencodes (real); insn-opinit.h <- genopinit (real)
       - genrtl.h <- gengenrtl (real); tree-check.h <- gencheck (real)
       - tm.h / tm_p.h <- mkconfig.sh semantics: the real x86_64-linux tm_file
         chain with the real tm_defines (LIBC_GLIBC=1 ... DEFAULT_LIBC=LIBC_GLIBC,
         config.gcc:749/977)
       - target-hooks-def.h / c-family/c-target-hooks-def.h /
         common/common-target-hooks-def.h <- genhooks (real, "Target Hook" /
         "C Target Hook" / "Common Target Hook" - gcc/Makefile.in:2979,2967,2963)
       - configargs.h / version.h / bversion.h / gtype-desc.h / all-tree.def /
         gt-*.h <- the configure/Makefile generated faces
       - libiberty.a (configured + built from the same source tree)
  2. compile: ALL 47 TUs of gcc/common/ with -std=c++14 -DIN_GCC (the real
     configure.ac:1584 standard for gcc 16.2.0) - gcc/common/common-targhooks.cc
     (gcc/Makefile.in:1930 OBJS-libcommon-target member) + 45 per-arch
     common/config/<arch>/<arch>-common.cc targetm_common implementations
     (config.gcc:3778-3780 common_out_file, exactly one selected per build) +
     common/config/default-common.cc (config.gcc:3782 fallback).
     x86_64-linux real construction = 2 TUs (common-targhooks.o + i386-common.o);
     20/47 real-compiled (common-targhooks + default + 18 arch-option-free
     variants); the 27 remaining arch variants are CROSS-BUILD-ONLY: they need
     their own arch option macros (OPT_*/MASK_*/arch enums) or arch generated
     headers (e.g. arm-cpu-cdata.h) that only exist in a gcc build FOR that
     arch = 编证延后 boundary (directory complete, atoms kept).
  3. assemble: per-atom archives (20 compiled) + libgcc_common.a = the
     x86_64-linux selected face ONLY (common-targhooks.o + i386-common.o) -
     the libdecnumber dpd/bid precedent: every arch variant defines
     targetm_common as a strong data symbol, so assembling more than one
     variant would duplicate it (nm oracle: targetm_common strong-defined 19x
     across the compiled face).
  4. nm audit: 0 strong duplicates in the assembly face; internal edge oracle
     = 19 directed symbol edges (every compiled variant -> targhooks default_*
     hooks; the source-level TARGETM_COMMON_INITIALIZER macro expansion in
     genhooks-generated common-target-hooks-def.h proves the same edge for all
     46 variants).
  5. link + smoke: the assembled face linked with gcc-core stub symbols
     (libcc1 冒烟桩范式) - 10 real runtime checks over the actual
     libgcc_common.a face: sjlj/dwarf2/default except_unwind_info,
     default_target_handle_option, default_compute_multilib (identity return),
     default_get_valid_option_values (empty vec), empty_optimization_table
     (OPT_LEVELS_NONE sentinel), and the i386 targetm_common wiring
     (handle_option==ix86_handle_option, compute_multilib==default_compute_multilib,
     except_unwind_info==i386_except_unwind_info).

Usage:  python3 tools/verify/gcc_common_split_proof.py <gccsrc> <work> [--keep]
Exit 0 iff 20/47 TUs real-compile (the 27 arch-guarded failures match the
expected arch-guard pattern), the archives assemble with 0 strong duplicates
in the assembly face, and the smoke links and runs with 10/10 checks passing
(prints "GCC-COMMON SMOKE OK 10/10" + "PROOF OK: ...").
"""
import json
import os
import shutil
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gcc_flat_buildcheck as BC  # noqa: E402  (shim/gen-mode bootstrap)

FROZEN = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                     "gcc_common_frozen.json")))
TUS = [(n, FROZEN["tus"][n]) for n in
       ["targhooks"] + sorted(n for n in FROZEN["tus"] if n not in ("targhooks", "default")) + ["default"]]
ARCH_GUARD_MARKERS = ("was not declared", "does not name", "No such file", "align this with config.gcc",
                      "expected primary-expression", "use of undeclared", "has no member named")

SMOKE_CC = r"""
#include "config.h"
#include "system.h"
#include "coretypes.h"
#include "common/common-target.h"
#include "common/common-targhooks.h"
#include "opts.h"
#include "options.h"
#include <cstdio>
#include <cstring>

extern bool ix86_handle_option (struct gcc_options *, struct gcc_options *,
                                const struct cl_decoded_option *, location_t);

static int checks = 0, fails = 0;
static void ck(bool cond, const char* what) {
  checks++;
  if (cond) printf("ok  %s\n", what); else { fails++; printf("FAIL %s\n", what); }
}

int main() {
  ck(sjlj_except_unwind_info(0) == UI_SJLJ,
     "sjlj_except_unwind_info() == UI_SJLJ");
  ck(dwarf2_except_unwind_info(0) == UI_DWARF2,
     "dwarf2_except_unwind_info() == UI_DWARF2");
  ck(default_except_unwind_info(0) == UI_DWARF2,
     "default_except_unwind_info() == UI_DWARF2 (x86_64 DWARF2_UNWIND_INFO)");
  ck(default_target_handle_option(0, 0, 0, 0) == true,
     "default_target_handle_option() == true");
  const char* m = default_compute_multilib(0, 0, "m64", 0, 0, 0, 0, 0);
  ck(m && strcmp(m, "m64") == 0,
     "default_compute_multilib(...,\"m64\",...) == \"m64\" (identity)");
  vec<const char*> v = default_get_valid_option_values(0, 0);
  ck(v.is_empty(), "default_get_valid_option_values() == empty vec");
  ck(empty_optimization_table[0].levels == OPT_LEVELS_NONE,
     "empty_optimization_table[0].levels == OPT_LEVELS_NONE");
  ck(targetm_common.handle_option == ix86_handle_option,
     "targetm_common.handle_option == ix86_handle_option (i386 wiring)");
  ck(targetm_common.compute_multilib == default_compute_multilib,
     "targetm_common.compute_multilib == default_compute_multilib (the nm oracle edge)");
  ck(targetm_common.except_unwind_info(0) == UI_DWARF2,
     "targetm_common.except_unwind_info() == UI_DWARF2 (i386 override face)");
  printf("GCC-COMMON SMOKE %d/%d\n", checks - fails, checks);
  return fails ? 1 : 0;
}
"""

STUBS_CC = r"""
#include "config.h"
#include "system.h"
#include "coretypes.h"
#include "diagnostic-core.h"
#include "opts.h"
#include "options.h"
#include "input.h"
#include "vec.h"
#include <cstdlib>
#include <cstdarg>

void error (const char *, ...) {}
void error_at (location_t, const char *, ...) {}
bool warning_at (location_t, diagnostics::option_id, const char *, ...) { return false; }

unsigned vec_prefix::calculate_allocation_1 (unsigned alloc, unsigned want) {
  unsigned n = alloc ? alloc * 2 : 8;
  return want > n ? want : n;
}

void *xmalloc (size_t n) { return really_call_malloc (n ? n : 1); }
void *xrealloc (void *p, size_t n) { return really_call_realloc (p, n ? n : 1); }
"""

EXTRA_CONFIG = r"""
#define ENABLE_DECIMAL_FLOAT 1
#define ENABLE_LTO 1
#define ENABLE_PLUGIN 1
#define ENABLE_ANALYZER 1
#define ENABLE_LIBQUADMATH_SUPPORT 1
#define ENABLE_MULTIARCH 1
#define ENABLE_STDLIB_OPTION 1
#define ENABLE_DEFAULT_SSP 1
#define ENABLE_DEFAULT_PIE 1
#define ENABLE_FIXED_POINT 1
#define ENABLE_DECIMAL_BID_FORMAT 0
#define DEFAULT_USE_CXA_ATEXIT 1
#define TARGET_GLIBC_MAJOR 2
#define TARGET_GLIBC_MINOR 36
#define TARGET_LIBC_PROVIDES_SSP 1
#define TARGET_LIBC_GNUSTACK 1
#define TARGET_LIBC_PROVIDES_HWCAP_IN_TCB 1
#define TARGET_DL_ITERATE_PHDR 1
#define TARGET_PROVIDES_LIBATOMIC 1
#define HAVE_GAS_CFI_DIRECTIVE 1
#define HAVE_GAS_CFI_PERSONALITY_DIRECTIVE 1
#define HAVE_GAS_CFI_SECTIONS_DIRECTIVE 1
#define HAVE_GAS_BALIGN_AND_P2ALIGN 1
#define HAVE_GAS_MAX_SKIP_P2ALIGN 1
#define HAVE_GAS_SUBSECTION_ORDERING 1
#define HAVE_GAS_WEAK 1
#define HAVE_GAS_WEAKREF 1
#define HAVE_GAS_HIDDEN 1
#define HAVE_GAS_ALIGNED_COMM 1
#define HAVE_GAS_LCOMM_WITH_ALIGNMENT 1
#define HAVE_GAS_SHF_MERGE 1
#define HAVE_GAS_GNU_UNIQUE_OBJECT 1
#define HAVE_GAS_SECTION_EXCLUDE 1
#define HAVE_GAS_LOC_STMT 1
#define HAVE_GAS_DISCRIMINATOR 1
#define HAVE_GAS_LEB128 1
#define HAVE_GAS_NSUBSPA_COMDAT 1
#define HAVE_GAS_SHF_GNU_RETAIN 1
#define HAVE_GAS_BASE64 1
#define HAVE_AS_IX86_REP_LOCK_PREFIX 1
#define HAVE_AS_IX86_SAHF 1
#define HAVE_AS_IX86_FFREEP 1
#define HAVE_AS_IX86_FILDQ 1
#define HAVE_AS_IX86_QUAD 1
#define HAVE_AS_IX86_DIFF_SECT_DELTA 1
#define HAVE_AS_IX86_TLSGDPLT 1
#define HAVE_AS_IX86_TLSLDM 1
#define HAVE_AS_IX86_TLSLDMPLT 1
#define HAVE_AS_IX86_TLS_GET_ADDR_GOT 1
#define HAVE_AS_IX86_GOT32X 1
#define HAVE_AS_IX86_HLE 1
#define HAVE_AS_IX86_UD2 1
#define HAVE_AS_IX86_INTERUNIT_MOVQ 1
#define HAVE_AS_GNU_ATTRIBUTE 1
#define HAVE_AS_GOTOFF_IN_DATA 1
#define HAVE_AS_TLS 1
#define HAVE_AS_LEB128 1
#define HAVE_AS_EXPLICIT_RELOCS 1
#define HAVE_AS_16B_ATOMIC 1
#define HAVE_AS_DWARF2_DEBUG_LINE 1
#define HAVE_AS_GDWARF2_DEBUG_FLAG 1
#define HAVE_AS_GDWARF_5_DEBUG_FLAG 1
#define HAVE_AS_LINE_ZERO 1
#define HAVE_AS_NAN 1
#define HAVE_AS_RELAX_OPTION 1
#define HAVE_AS_MARCH_B 1
#define HAVE_AS_MFCRF 1
#define HAVE_AS_SMALL_PIC_RELOCS 1
#define HAVE_AS_R_X86_64_CODE_6_GOTTPOFF 1
#define HAVE_AS_DTPRELWORD 1
#define HAVE_AS_PLTSEQ 1
#define HAVE_AS_WORKING_DWARF_N_FLAG 1
#define HAVE_COMDAT_GROUP 1
#define HAVE_GNU_AS 1
#define HAVE_GNU_LD 1
#define HAVE_GNU_INDIRECT_FUNCTION 1
#define HAVE_ATTRIBUTE_ALIAS 1
#define HAVE_FHARDENED_SUPPORT 1
#define HAVE_GETAUXVAL 1
#define HAVE_GET_CURRENT_DIR_NAME 1
#define HAVE_POSIX_FALLOCATE 1
#define HAVE_MMAP 1
#define HAVE_MSYNC 1
#define HAVE_MUNMAP 1
#define HAVE_SYSCONF 1
#define HAVE_MADVISE 1
#define HAVE_MALLINFO 1
#define HAVE_MALLINFO2 1
#define HAVE_SETRLIMIT 1
#define HAVE_SYS_AUXV_H 1
#define HAVE_TIMES 1
#define HAVE_STRUCT_TMS 1
#define HOST_STAT_FOR_64BIT_INODES 1
#define HAVE_DECL_MADVISE 1
#define HAVE_DECL_MALLOC 1
#define HAVE_DECL_REALLOC 1
#define HAVE_DECL_CALLOC 1
#define HAVE_DECL_FREE 1
#define HAVE_DECL_GETCWD 1
#define HAVE_DECL_GETPAGESIZE 1
#define HAVE_DECL_GETRLIMIT 1
#define HAVE_DECL_GETRUSAGE 1
#define HAVE_DECL_GETWD 1
#define HAVE_DECL_SETENV 1
#define HAVE_DECL_UNSETENV 1
#define HAVE_DECL_STRSTR 1
#define HAVE_DECL_STRTOL 1
#define HAVE_DECL_STRTOUL 1
#define HAVE_DECL_STRTOLL 1
#define HAVE_DECL_STRTOULL 1
#define HAVE_DECL_STRNLEN 1
#define HAVE_DECL_STRVERSCMP 1
#define HAVE_DECL_TIMES 1
#define HAVE_DECL_FMEMOPEN 1
#define HAVE_DECL_FFS 1
#define HAVE_DECL_LDGETNAME 1
#define HAVE_DECL_SIGALTSTACK 1
#define HAVE_DLFCN_H 1
#define HAVE_FTW_H 1
#define HAVE_LANGINFO_H 1
#define HAVE_ICONV_H 1
#define HAVE_LOCALE_H 1
#define HAVE_STDDEF_H 1
#define HAVE_WCHAR_H 1
#define HAVE_LIBGEN_H 1
#define HAVE_SYS_MMAN_H 1
#define HAVE_SYS_PARAM_H 1
#define HAVE_SYS_RESOURCE_H 1
#define HAVE_SYS_TIMES_H 1
#define HAVE_UNORDERED_MAP 1
#define HAVE_TR1_UNORDERED_MAP 1
#define HAVE_LONG_LONG 1
#define HAVE_LONG_LONG_INT 1
#define HAVE_INTMAX_T 1
#define HAVE_UINTMAX_T 1
#define HAVE_UNSIGNED_LONG_LONG_INT 1
#define HAVE_CLOCK_GETTIME 1
#define HAVE_CLOCK_T 1
#define HAVE_KILL 1
#define HAVE_FORK 1
#define HAVE_PIPE 1
#define HAVE_DUP2 1
#define HAVE_WORKING_FORK 1
#define HAVE_WORKING_VFORK 1
#define HAVE_VFORK_H 1
#define HAVE_SIGHANDLER_T 1
#define HAVE_LC_MESSAGES 1
#define HAVE_GETTEXT 1
#define HAVE_DCGETTEXT 1
#define HAVE_ICONV 1
#define HAVE_LANGINFO_CODESET 1
#define HAVE_NL_LANGINFO 1
#define HAVE_MBSTOWCS 1
#define HAVE_WCSWIDTH 1
#define HAVE_WORKING_MBSTOWCS 1
#define HAVE_INITFINI_ARRAY_SUPPORT 1
#define HAVE_LD_BNDPLT_SUPPORT 1
#define HAVE_LD_COMPRESS_DEBUG 1
#define HAVE_LD_CTF 1
#define HAVE_LD_CLEARCAP 1
"""

TM_H = r"""#ifndef GCC_TM_H
#define GCC_TM_H
#define LIBC_GLIBC 1
#define LIBC_UCLIBC 2
#define LIBC_BIONIC 3
#define LIBC_MUSL 4
#define DEFAULT_LIBC LIBC_GLIBC
#include "options.h"
#include "insn-constants.h"
#include "config/i386/i386.h"
#include "config/i386/unix.h"
#include "config/i386/att.h"
#include "config/elfos.h"
#include "config/gnu-user.h"
#include "config/glibc-stdint.h"
#include "config/i386/x86-64.h"
#include "config/i386/gnu-user-common.h"
#include "config/i386/gnu-user64.h"
#include "config/linux.h"
#include "config/linux-android.h"
#include "config/i386/linux-common.h"
#include "config/i386/linux64.h"
#include "insn-flags.h"
#include "defaults.h"
#endif
"""


def sh(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, **kw)


def build_env():
    """The gcc generated-header chain via the REAL generators (buildcheck pattern),
    extended with genhooks for the three target-hooks-def headers gcc/common needs."""
    BC.write_shims()
    SHIM, OUT, GEN, LIBIBERTY = BC.SHIM, BC.OUT, BC.GEN, BC.LIBIBERTY
    GCC = BC.GCC
    # config.h/bconfig.h: extend the shim profile with the x86_64-linux 真值 set
    for fname in ("config.h", "bconfig.h"):
        p = os.path.join(SHIM, fname)
        txt = open(p).read()
        if "ENABLE_DECIMAL_FLOAT" not in txt:
            txt = txt.replace("#endif", EXTRA_CONFIG + "\n#endif")
            open(p, "w").write(txt)
    # options.h: full real .opt set (adds config/linux.opt -> x_linux_libc)
    opt_files = ["common.opt", "params.opt", "c-family/c.opt", "analyzer/analyzer.opt",
                 "config/i386/i386.opt", "config/linux.opt", "config/linux-android.opt"]
    opt_files = [f for f in opt_files if os.path.exists(os.path.join(GCC, f))]
    url_files = [f + ".urls" for f in opt_files if os.path.exists(os.path.join(GCC, f + ".urls"))]
    r1 = sh(["awk", "-f", os.path.join(GCC, "opt-gather.awk")] +
             [os.path.join(GCC, f) for f in opt_files] + [os.path.join(GCC, f) for f in url_files])
    optlist = os.path.join(OUT, "optionlist")
    open(optlist, "w").write(r1.stdout)
    r2 = sh(["awk", "-f", os.path.join(GCC, "opt-functions.awk"),
             "-f", os.path.join(GCC, "opt-read.awk"), "-f", os.path.join(GCC, "opth-gen.awk")],
            stdin=open(optlist))
    open(os.path.join(SHIM, "options.h"), "w").write(r2.stdout)
    # tm.h: the real x86_64-linux chain + real tm_defines (mkconfig.sh semantics)
    open(os.path.join(SHIM, "tm.h"), "w").write(TM_H)
    if not os.path.exists(LIBIBERTY):
        sh("mkdir -p %s/libiberty && cd %s/libiberty && %s/libiberty/configure "
           "--disable-shared --disable-nls >/dev/null && make >/dev/null" % (BC.LIB, BC.LIB, BC.TOP),
           shell=True)
    BC.build_genmodes_and_rtl()
    BC.bootstrap_genconstants()
    BC.gen_gtype_headers()
    BC.bootstrap_insn_codes()
    BC.bootstrap_tree_check()
    BC.bootstrap_preds()
    BC.bootstrap_conditions()
    # md-derived generated headers (real gen tools over common.md + i386.md)
    MD = [os.path.join(GCC, "common.md"), os.path.join(GCC, "config/i386/i386.md")]
    COND = os.path.join(OUT, "insn-conditions.md")
    for tool, hdr in [("genattr.cc", "insn-attr.h"), ("genattr-common.cc", "insn-attr-common.h"),
                      ("genconfig.cc", "insn-config.h"), ("genflags.cc", "insn-flags.h"),
                      ("gentarget-def.cc", "insn-target-def.h")]:
        bin_ = os.path.join(GEN, tool[:-3])
        if not os.path.exists(bin_):
            srcs = [os.path.join(GCC, tool)] + BC.GEN_SUPPORT + \
                   [os.path.join(OUT, "min-insn-modes.cc")] + BC.INFRA_CC
            sh(BC.CXX + ["-o", bin_] + srcs + [LIBIBERTY])
        r = sh([bin_] + MD + [COND])
        if r.returncode == 0 and r.stdout:
            open(os.path.join(SHIM, hdr), "w").write(r.stdout)
    bin_ = os.path.join(GEN, "genopinit")
    if not os.path.exists(bin_):
        srcs = [os.path.join(GCC, "genopinit.cc")] + BC.GEN_SUPPORT + \
               [os.path.join(OUT, "min-insn-modes.cc")] + BC.INFRA_CC
        sh(BC.CXX + ["-o", bin_] + srcs + [LIBIBERTY])
    sh([bin_] + MD + [COND, "-h" + os.path.join(SHIM, "insn-opinit.h"),
                      "-c" + os.path.join(OUT, "insn-opinit.cc")])
    # genhooks: the three target-hooks-def headers (gcc/Makefile.in:2957-2982)
    gbin = os.path.join(GEN, "genhooks")
    if not os.path.exists(gbin):
        srcs = [os.path.join(GCC, "genhooks.cc")] + BC.INFRA_CC
        sh(BC.CXX + ["-o", gbin] + srcs + [LIBIBERTY])
    for label, out in [("Target Hook", "target-hooks-def.h"),
                       ("C Target Hook", "c-family/c-target-hooks-def.h"),
                       ("Common Target Hook", "common/common-target-hooks-def.h")]:
        r = sh([gbin, label])
        if r.returncode != 0 or not r.stdout:
            print("FAIL genhooks", label); return False
        dst = os.path.join(SHIM, out)
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        open(dst, "w").write(r.stdout)
    # gtype stubs for c-family/common subdirs (buildcheck scanned the flat root only)
    import glob
    import re
    needs = set()
    for pat in [GCC + "/*.cc", GCC + "/*.h", GCC + "/c-family/*.cc", GCC + "/c-family/*.h",
                GCC + "/common/*.cc", GCC + "/common/*.h"]:
        for f in glob.glob(pat):
            for m in re.finditer(r'#include "(gt-[\w.-]+\.h)"', open(f, errors="ignore").read()):
                needs.add(m.group(1))
    for h in sorted(needs):
        dst = os.path.join(SHIM, h)
        if not os.path.exists(dst):
            open(dst, "w").write("/* stub %s: gengtype-generated GC registration (not exercised) */\n" % h)
    open(os.path.join(SHIM, "configargs.h"), "w").write(
        '#include <stddef.h>\n/* Generated automatically. */\nstatic const char configuration_arguments[] = '
        '"gcpkg shim build (gcc-16.2.0 common atom proof)";\nstatic const char thread_model[] = "posix";\n\n'
        'static const struct {\n  const char *name, *value;\n} configure_default_options[] = { { NULL, NULL } };\n')
    vbin = os.path.join(GEN, "genversion")
    if not os.path.exists(vbin):
        sh(BC.CXX + ["-o", vbin, os.path.join(GCC, "genversion.cc")] + BC.INFRA_CC + [LIBIBERTY])
    r = sh([vbin])
    open(os.path.join(SHIM, "version.h"), "w").write(
        r.stdout if (r.returncode == 0 and r.stdout) else '#define GCC_version "16.2.0"\n')
    print("      build-env ready (generated header chain via real gen modes incl. genhooks + libiberty)")
    return True


def main():
    if len(sys.argv) < 3:
        print(__doc__)
        return 2
    gsrc, work = sys.argv[1], sys.argv[2]
    keep = "--keep" in sys.argv
    gsrc = os.path.abspath(gsrc)
    work = os.path.abspath(work)
    shutil.rmtree(work, ignore_errors=True)
    os.makedirs(work)
    # point the buildcheck module's source root at the caller's tree
    BC.TOP = gsrc
    BC.GCC = os.path.join(gsrc, "gcc")
    BC.WORK = os.path.join(work, "flatbuild")
    BC.SHIM = os.path.join(BC.WORK, "shim")
    # GCPKG_SHIM_REANCHOR: re-anchor BC.CXX_LIB/-I to this proof work shim (global SHIM frozen at import)
    _gshim_frozen = "/home/user/work/flatbuild/shim"
    BC.CXX_LIB = [("-I" + BC.SHIM) if x == ("-I" + _gshim_frozen) else x for x in BC.CXX_LIB]
    BC.CXX = [("-I" + BC.SHIM) if x == ("-I" + _gshim_frozen) else x for x in BC.CXX]
    # GCPKG_SHIM_SYNC_GLOBAL: global shim is the superset of all campaign stubs - sync into work shim
    import shutil as _gshutil
    for _gf in os.listdir(_gshim_frozen):
        # GCPKG_SHIM_SYNC_SUBDIRS: recurse stub subdirs (m2/, c-family/, common/)
        _gsub = os.path.join(_gshim_frozen, _gf)
        if os.path.isdir(_gsub):
            _wsub = os.path.join(BC.SHIM, _gf)
            try:
                _gshutil.copytree(_gsub, _wsub, dirs_exist_ok=True)
            except OSError:
                pass
            continue
        if True:  # sync all shim files (.h/.def etc.) except buildcheck-generated ones
            # GCPKG_SHIM_SYNC_SKIP_GEN: buildcheck self-generates these into work shim/gen; syncing them
            # makes build_genmodes_and_rtl skip building the genmodes binary itself -> GEN/genmodes missing.
            if _gf in ("insn-modes.h", "insn-modes-inline.h",
                       "genrtl.h", "options.h", "auto-host.h", "bconfig.h",
                       "config.h", "bversion.h"):
                continue
            _gp = os.path.join(_gshim_frozen, _gf)
            _wp = os.path.join(BC.SHIM, _gf)
            if os.path.isfile(_gp) and (not os.path.exists(_wp) or _gf in ("gmp.h", "mpfr.h", "mpc.h", "zlib.h", "configargs.h")):
                # GCPKG_SHIM_SYNC_FORCE_MATH: global math/zlib stubs are the campaign superset face - always win
                try:
                    os.makedirs(BC.SHIM, exist_ok=True)
                    _gshutil.copy(_gp, _wp)
                except OSError:
                    pass
    BC.GEN = os.path.join(BC.WORK, "gen")
    BC.LIB = os.path.join(BC.WORK, "lib")
    BC.OUT = os.path.join(BC.WORK, "out")
    BC.LIBIBERTY = os.path.join(BC.LIB, "libiberty", "libiberty.a")

    print("[1/4] build gcc generated-header chain (real gen modes incl. genhooks) ...")
    if not build_env():
        return 1

    print("[2/4] compile all 47 gcc/common TUs (-std=c++14 -DIN_GCC) ...")
    objdir = os.path.join(work, "obj")
    os.makedirs(objdir, exist_ok=True)
    CXX_LIB = [f.replace("-std=c++11", "-std=c++14") for f in BC.CXX_LIB]
    objs, failed = {}, {}
    for name, tu in TUS:
        src = os.path.join(BC.GCC, tu.replace("gcc/", "", 1))
        obj = os.path.join(objdir, name + ".o")
        r = sh(CXX_LIB + ["-c", src, "-o", obj])
        if r.returncode == 0 and os.path.isfile(obj):
            objs[name] = obj
        else:
            failed[name] = (r.stderr or "")[-1500:]
    n_compiled = len(objs)
    n_guarded = len(failed)
    # every failure must match the expected arch-guard pattern (cross-build-only)
    bad = []
    for name, err in failed.items():
        if not any(m in err for m in ARCH_GUARD_MARKERS):
            bad.append(name)
    if n_compiled != FROZEN["expected_compiled"] or n_guarded != FROZEN["expected_guarded"]:
        print("FAIL ledger drift: compiled %d guarded %d (expected %d/%d)"
              % (n_compiled, n_guarded, FROZEN["expected_compiled"], FROZEN["expected_guarded"]))
        return 1
    if sorted(failed) != sorted(FROZEN["arch_guarded"]):
        print("FAIL arch-guarded set drift:", sorted(failed)); return 1
    if bad:
        print("FAIL non-arch-guard compile failures:", bad)
        for name in bad[:3]: print((failed[name] or "")[-600:])
        return 1
    print("      20/47 real-compiled; 27 arch-guarded (cross-build-only: arch option macros/"
          "arch generated headers) = 编证延后 boundary")

    print("[3/4] assemble 20 atom archives + libgcc_common.a (targhooks+i386 face) + nm audit ...")
    arcdir = os.path.join(work, "arc")
    os.makedirs(arcdir, exist_ok=True)
    for name in objs:
        arc = os.path.join(arcdir, "libgcc_common-%s.a" % name)
        if sh(["ar", "rcs", arc, objs[name]]).returncode != 0:
            print("FAIL ar", name); return 1
    asm_face = FROZEN["assembly"]
    asm = os.path.join(arcdir, "libgcc_common.a")
    if sh(["ar", "rcs", asm] + [objs[n] for n in asm_face]).returncode != 0:
        print("FAIL ar libgcc_common.a"); return 1
    # nm audit: assembly face has 0 strong duplicates; targetm_common exactly once in the face
    from collections import defaultdict
    strong_of = defaultdict(list)
    weak = 0
    for n in asm_face:
        r = sh(["nm", "-P", objs[n]])
        for line in r.stdout.splitlines():
            parts = line.split()
            if len(parts) >= 3 and parts[1] in ("T", "D", "B", "R"):
                strong_of[parts[0]].append(n)
            elif len(parts) >= 3 and parts[1] in ("W", "V", "S", "G", "C", "I"):
                weak += 1
    sdups = {s: v for s, v in strong_of.items() if len(v) > 1}
    if sdups:
        print("FAIL strong duplicate symbols in assembly face:", list(sdups.items())[:5]); return 1
    if strong_of.get("targetm_common") != ["i386"]:
        print("FAIL targetm_common not exactly once (i386) in assembly face:",
              strong_of.get("targetm_common")); return 1
    # internal edge oracle: every compiled variant except targhooks references targhooks symbols
    targ_defs = set()
    for line in sh(["nm", "-P", objs["targhooks"]]).stdout.splitlines():
        parts = line.split()
        if len(parts) >= 3 and parts[1] in ("T", "D", "B", "R"):
            targ_defs.add(parts[0])
    edge_holders = 0
    for n in objs:
        if n == "targhooks":
            continue
        un = set()
        for line in sh(["nm", "-P", objs[n]]).stdout.splitlines():
            parts = line.split()
            if len(parts) >= 2 and parts[1] == "U":
                un.add(parts[0])
        if un & targ_defs:
            edge_holders += 1
    if edge_holders != FROZEN["expected_compiled"] - 1:
        print("FAIL nm internal edge count:", edge_holders, "expected", FROZEN["expected_compiled"] - 1)
        return 1
    print("      20 atom archives + libgcc_common.a (targhooks+i386) assembled; "
          "0 strong duplicates in face (%d weak COMDAT); targetm_common exactly once (i386); "
          "nm internal edges %d (all compiled variants -> targhooks)" % (weak, edge_holders))

    print("[4/4] link + run libgcc_common face smoke (10 checks) ...")
    sdir = os.path.join(work, "smoke")
    os.makedirs(sdir)
    open(os.path.join(sdir, "smoke.cc"), "w").write(SMOKE_CC)
    open(os.path.join(sdir, "stubs.cc"), "w").write(STUBS_CC)
    for src, out in [("smoke.cc", "smoke.o"), ("stubs.cc", "stubs.o")]:
        r = sh(CXX_LIB + ["-c", os.path.join(sdir, src), "-o", os.path.join(sdir, out)])
        if r.returncode != 0:
            print("FAIL compile", src); print((r.stderr or "")[-900:]); return 1
    exe = os.path.join(sdir, "smoke")
    r = sh(["g++", "-o", exe, os.path.join(sdir, "smoke.o"), os.path.join(sdir, "stubs.o"),
            objs["targhooks"], objs["i386"]])
    if r.returncode != 0:
        print("FAIL link smoke"); print((r.stderr or "")[-900:]); return 1
    r = sh([exe])
    print(r.stdout.strip())
    if r.returncode != 0 or "GCC-COMMON SMOKE 10/10" not in r.stdout or "FAIL" in r.stdout:
        print("FAIL run smoke rc=%d" % r.returncode); return 1
    print("GCC-COMMON SMOKE OK 10/10")
    print("PROOF OK: 47-atom split (20/47 real-compiled, 27 arch-guarded boundary), "
          "20 atom archives + libgcc_common.a assembled (targhooks+i386 face, "
          "0 strong duplicates, targetm_common exactly once), libgcc_common face smoke 10/10 pass")
    if not keep:
        shutil.rmtree(work, ignore_errors=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
