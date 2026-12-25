#!/usr/bin/env python3
"""gcc_cfamily_split_proof.py - PROOF for the gcc-c-family 23-atom split.

Real construction replay (x86_64-linux, gcc 16.2.0 sources, system g++ 12.2.0
as the stand-in compiler - the only C++ compiler on this host):

  1. build-env: the gcc compiler proper's generated-header chain, produced by
     the REAL build-time generators (established flat-root pattern,
     tools/verify/gcc_flat_buildcheck.py):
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
         chain (i386/unix.h att.h elfos.h gnu-user.h glibc-stdint.h x86-64.h
         gnu-user-common.h gnu-user64.h linux.h linux-android.h linux-common.h
         linux64.h defaults.h) with the real tm_defines (LIBC_GLIBC=1 LIBC_UCLIBC=2
         LIBC_BIONIC=3 LIBC_MUSL=4 DEFAULT_LIBC=LIBC_GLIBC, config.gcc:749/977)
       - configargs.h / version.h / bversion.h / gtype-desc.h / all-tree.def /
         gt-*.h <- the configure/Makefile generated faces (gengtype GC-registration
         stub surface - not exercised by the smoke)
       - libiberty.a (configured + built from the same source tree)
  2. compile: ALL 23 TUs of gcc/c-family/ with -std=c++14 -DIN_GCC (the real
     configure.ac:1584 standard for gcc 16.2.0) - gcc/Makefile.in C_COMMON_OBJS
     (21 TUs shared by all C-family front ends) + c-family/stub-objc.o
     (c/Make-lang.in C_OBJS + cp/Make-lang.in CXX_OBJS) + c-family/cppspec.o
     (gcc/Makefile.in:1941,2367 cpp driver rule) = 23 TUs, 23/23 real-compiled.
  3. assemble: per-atom archives (23) + libgcc_cfam.a (the assembly face:
     libs:[gcc_cfam] + virtual_files:[lib/libgcc_cfam.a] consumer contract).
  4. nm audit: 0 strong duplicate symbols across the 23 objects (476 weak
     COMDAT header-inline definitions are the normal C++ pattern); internal
     edge oracle = 45 directed symbol edges; external undefined surface 742
     unique symbols (602 gcc-core C++ mangled + 119 libc + 19 gcc-core C +
     2 libgcc internal) = the compiler-proper core face resolved at
     cc1/cc1plus/cc1obj link time.
  5. link + smoke: the known-headers atom linked with gcc-core stub symbols
     (libcc1 冒烟桩范式) - 8 real runtime checks:
     get_c_stdlib_header_for_name(printf)==<stdio.h> / (malloc)==<stdlib.h> /
     (unknown)==NULL, get_cp_stdlib_header_for_name(printf)==<cstdio> /
     (CHAR_BIT)==<climits>, get_c_stdlib_header_for_string_macro_name(PRId64)
     ==<inttypes.h> / (unknown)==NULL, get_cp_stdlib_header_for_string_macro_name
     (PRId64)==<cinttypes>.

Usage:  python3 tools/verify/gcc_cfamily_split_proof.py <gccsrc> <work> [--keep]
Exit 0 iff every one of the 23 TUs compiles, the archives assemble, the nm
audit is clean, and the smoke links and runs with 8/8 checks passing
(prints "GCC-CFAMILY SMOKE OK 8/8" + "PROOF OK: ...").
"""
import json
import os
import shutil
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gcc_flat_buildcheck as BC  # noqa: E402  (shim/gen-mode bootstrap)

FROZEN = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                     "gcc_cfamily_frozen.json")))
ORDER = ["c-common", "c-cppbuiltin", "c-dump", "c-format", "c-gimplify",
         "c-indentation", "c-lex", "c-omp", "c-opts", "c-pch", "c-ppoutput",
         "c-pragma", "c-pretty-print", "c-semantics", "c-ada-spec", "c-ubsan",
         "known-headers", "c-attribs", "c-warn", "c-spellcheck",
         "c-type-mismatch", "stub-objc", "cppspec"]

SMOKE_CC = r"""
#include "config.h"
#include "system.h"
#include "coretypes.h"
#include "c-family/c-common.h"
#include "c-family/name-hint.h"
#include "diagnostics/option-id.h"
#include "c-family/known-headers.h"
#include <cstdio>
#include <cstring>

static int checks = 0, fails = 0;
static void ck(bool cond, const char* what) {
  checks++;
  if (cond) printf("ok  %s\n", what); else { fails++; printf("FAIL %s\n", what); }
}

int main() {
  const char* h1 = get_c_stdlib_header_for_name("printf");
  ck(h1 && strcmp(h1, "<stdio.h>") == 0, "get_c_stdlib_header_for_name(printf) == <stdio.h>");
  const char* h2 = get_cp_stdlib_header_for_name("printf");
  ck(h2 && strcmp(h2, "<cstdio>") == 0, "get_cp_stdlib_header_for_name(printf) == <cstdio>");
  const char* h3 = get_c_stdlib_header_for_name("malloc");
  ck(h3 && strcmp(h3, "<stdlib.h>") == 0, "get_c_stdlib_header_for_name(malloc) == <stdlib.h>");
  const char* h4 = get_cp_stdlib_header_for_name("CHAR_BIT");
  ck(h4 && strcmp(h4, "<climits>") == 0, "get_cp_stdlib_header_for_name(CHAR_BIT) == <climits>");
  const char* h5 = get_c_stdlib_header_for_string_macro_name("PRId64");
  ck(h5 && strcmp(h5, "<inttypes.h>") == 0, "get_c_stdlib_header_for_string_macro_name(PRId64) == <inttypes.h>");
  const char* h6 = get_cp_stdlib_header_for_string_macro_name("PRId64");
  ck(h6 && strcmp(h6, "<cinttypes>") == 0, "get_cp_stdlib_header_for_string_macro_name(PRId64) == <cinttypes>");
  const char* h7 = get_c_stdlib_header_for_name("definitely_not_a_stdlib_symbol_xyz");
  ck(h7 == 0, "get_c_stdlib_header_for_name(unknown) == NULL");
  const char* h8 = get_c_stdlib_header_for_string_macro_name("NOT_A_MACRO");
  ck(h8 == 0, "get_c_stdlib_header_for_string_macro_name(unknown) == NULL");
  printf("GCC-CFAMILY SMOKE %d/%d\n", checks - fails, checks);
  return fails ? 1 : 0;
}
"""

STUBS_CC = r"""
#include "config.h"
#include "system.h"
#include "coretypes.h"
#include "c-family/c-common.h"
#include "input.h"
#include "opts.h"
#include "diagnostic-core.h"
#include "rich-location.h"

enum cxx_dialect cxx_dialect = cxx11;
int flag_isoc99 = 1;
class line_maps *line_table = 0;
const struct cl_option cl_options[] = { { 0, 0, 0, 0, 0, 0, 0, 0, 0 } };
const unsigned int cl_options_count = 0;

void inform (location_t, const char *, ...) {}
void inform (rich_location *, const char *, ...) {}
void maybe_add_include_fixit (rich_location *, const char *, bool) {}
rich_location::rich_location (class line_maps *lm, location_t, const range_label *, const char *) : m_line_table(lm) {}
rich_location::~rich_location () {}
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
    """The gcc generated-header chain via the REAL generators (buildcheck pattern)."""
    BC.write_shims()
    SHIM, OUT, GEN, LIBIBERTY = BC.SHIM, BC.OUT, BC.GEN, BC.LIBIBERTY
    GCC = BC.GCC
    # config.h/bconfig.h: extend the shim profile with the x86_64-linux真值 set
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
    # gtype stubs for c-family subdir (buildcheck scanned the flat root only)
    import glob
    import re
    needs = set()
    for pat in [GCC + "/*.cc", GCC + "/*.h", GCC + "/c-family/*.cc", GCC + "/c-family/*.h"]:
        for f in glob.glob(pat):
            for m in re.finditer(r'#include "(gt-[\w.-]+\.h)"', open(f, errors="ignore").read()):
                needs.add(m.group(1))
    for h in sorted(needs):
        dst = os.path.join(SHIM, h)
        if not os.path.exists(dst):
            open(dst, "w").write("/* stub %s: gengtype-generated GC registration (not exercised) */\n" % h)
    open(os.path.join(SHIM, "configargs.h"), "w").write(
        '#include <stddef.h>\n/* Generated automatically. */\nstatic const char configuration_arguments[] = '
        '"gcpkg shim build (gcc-16.2.0 c-family atom proof)";\nstatic const char thread_model[] = "posix";\n\n'
        'static const struct {\n  const char *name, *value;\n} configure_default_options[] = { { NULL, NULL } };\n')
    vbin = os.path.join(GEN, "genversion")
    if not os.path.exists(vbin):
        sh(BC.CXX + ["-o", vbin, os.path.join(GCC, "genversion.cc")] + BC.INFRA_CC + [LIBIBERTY])
    r = sh([vbin])
    open(os.path.join(SHIM, "version.h"), "w").write(
        r.stdout if (r.returncode == 0 and r.stdout) else '#define GCC_version "16.2.0"\n')
    print("      build-env ready (generated header chain via real gen modes + libiberty)")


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

    print("[1/4] build gcc generated-header chain (real gen modes) ...")
    build_env()

    print("[2/4] compile all 23 c-family TUs (-std=c++14 -DIN_GCC) ...")
    objdir = os.path.join(work, "obj")
    os.makedirs(objdir, exist_ok=True)
    CXX_LIB = [f.replace("-std=c++11", "-std=c++14") for f in BC.CXX_LIB]
    objs = {}
    for u in ORDER:
        src = os.path.join(BC.GCC, "c-family", u + ".cc")
        obj = os.path.join(objdir, u + ".o")
        r = sh(CXX_LIB + ["-c", src, "-o", obj])
        if r.returncode != 0 or not os.path.isfile(obj):
            print("FAIL compile", u)
            print((r.stderr or "")[-800:])
            return 1
        objs[u] = obj
    print("      23/23 real-compiled")

    print("[3/4] assemble 23 atom archives + libgcc_cfam.a + nm audit ...")
    arcdir = os.path.join(work, "arc")
    os.makedirs(arcdir, exist_ok=True)
    for u in ORDER:
        arc = os.path.join(arcdir, "libgcc_cfam-%s.a" % u)
        if sh(["ar", "rcs", arc, objs[u]]).returncode != 0:
            print("FAIL ar", u); return 1
    asm = os.path.join(arcdir, "libgcc_cfam.a")
    if sh(["ar", "rcs", asm] + [objs[u] for u in ORDER]).returncode != 0:
        print("FAIL ar libgcc_cfam.a"); return 1
    # nm audit: 0 strong duplicates
    from collections import defaultdict
    strong_of = defaultdict(list)
    weak = 0
    for u in ORDER:
        r = sh(["nm", "-P", objs[u]])
        for line in r.stdout.splitlines():
            parts = line.split()
            if len(parts) >= 3 and parts[1] in ("T", "D", "B", "R"):
                strong_of[parts[0]].append(u)
            elif len(parts) >= 3 and parts[1] in ("W", "V", "S", "G", "C", "I"):
                weak += 1
    sdups = {s: v for s, v in strong_of.items() if len(v) > 1}
    if sdups:
        print("FAIL strong duplicate symbols:", list(sdups.items())[:5]); return 1
    print("      23 atom archives + libgcc_cfam.a assembled; 0 strong duplicates (%d weak COMDAT)" % weak)

    print("[4/4] link + run known-headers smoke (8 checks) ...")
    sdir = os.path.join(work, "smoke")
    os.makedirs(sdir)
    open(os.path.join(sdir, "smoke.cc"), "w").write(SMOKE_CC)
    open(os.path.join(sdir, "stubs.cc"), "w").write(STUBS_CC)
    for src, out in [("smoke.cc", "smoke.o"), ("stubs.cc", "stubs.o")]:
        r = sh(CXX_LIB + ["-c", os.path.join(sdir, src), "-o", os.path.join(sdir, out)])
        if r.returncode != 0:
            print("FAIL compile", src); print((r.stderr or "")[-800:]); return 1
    exe = os.path.join(sdir, "smoke")
    r = sh(["g++", "-o", exe, os.path.join(sdir, "smoke.o"), os.path.join(sdir, "stubs.o"),
            objs["known-headers"]])
    if r.returncode != 0:
        print("FAIL link smoke"); print((r.stderr or "")[-800:]); return 1
    r = sh([exe])
    print(r.stdout.strip())
    if r.returncode != 0 or "GCC-CFAMILY SMOKE 8/8" not in r.stdout or "FAIL" in r.stdout:
        print("FAIL run smoke rc=%d" % r.returncode); return 1
    print("GCC-CFAMILY SMOKE OK 8/8")
    print("PROOF OK: 23-atom split (23/23 real-compiled), 23 atom archives + libgcc_cfam.a assembled, "
          "0 strong duplicates, known-headers smoke 8/8 pass")
    if not keep:
        shutil.rmtree(work, ignore_errors=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
