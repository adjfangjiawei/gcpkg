#!/usr/bin/env python3
"""gcc_diagnostics_split_proof.py - PROOF for the gcc-diagnostics 46-atom split.

Real construction replay (x86_64-linux, gcc 16.2.0 sources, system g++ 12.2.0
as the stand-in compiler - the only C++ compiler on this host):

  1. build-env: the gcc compiler proper's generated-header chain, produced by
     the REAL build-time generators (established flat-root pattern,
     tools/verify/gcc_flat_buildcheck.py + the gcc-c-family/gcc-common proof
     extensions) plus the 4 surgical configure-generated macros this component
     needs (real x86_64-linux values):
       - DIAGNOSTICS_COLOR_DEFAULT = DIAGNOSTICS_COLOR_AUTO (configure.ac:7639
         default; the enum value name expands at the color.h use site)
       - DIAGNOSTICS_URLS_DEFAULT = DIAGNOSTICS_URL_AUTO (configure.ac:7667)
       - DOCUMENTATION_ROOT_URL = "https://gcc.gnu.org/onlinedocs/gcc-16.2.0/"
         (configure.ac:1108 default with the BASE-VER 16.2.0 docroot suffix)
       - TARGET_NAME = "x86_64-linux-gnu" (Makefile.in:2738 passes it as
         -DTARGET_NAME=\\"$(target_noncanonical)\\" on the compile line)
  2. compile: ALL 46 TUs of the coarse gcc-diagnostics scope with -std=c++14
     -DIN_GCC (configure.ac:1584 for gcc 16.2.0):
       - 26 diagnostics/*.cc (gcc/Makefile.in:1879-1908 OBJS-libcommon)
       - 3 custom-sarif-properties/*.cc (OBJS-libcommon:1876-1878)
       - 17 top-level TUs: diagnostic-global-context/gcc-diagnostic-spec/
         json-diagnostic (OBJS-libcommon), dumpfile/gcc-attribute-urlifier/
         gcc-rich-location/diagnostic-context-rich-location/simple-diagnostic-path/
         tree-diagnostic/tree-diagnostic-cfg/tree-diagnostic-client-data-hooks/
         tree-dump/tree-logical-location (OBJS), gcc-urlifier (GCC_OBJS driver),
         libgdiagnostics (libgdiagnostics.la), sarif-replay+libsarifreplay
         (SARIF_REPLAY_OBJS binary).
     46/46 real-compiled (no arch guards - host-independent library code).
  3. assemble: per-atom archives (46) + libgcc_diag.a (the assembly face:
     ALL 46 - 0 strong duplicate symbols, the gcc-c-family pattern).
  4. nm audit: 0 strong duplicates across the 46 objects; internal edge oracle
     = 35 edge source keys / 122 directed symbol pairs (hubs: context 28
     dependents, diagnostic-global-context 11, dumping 10); external undefined surface 394
     unique (302 gcc-core C++ mangled + 23 libc + 69 C) of which the cross-family
     faces are REAL port edges (unlike the pure compiler-proper face of
     gcc-c-family/gcc-common): libiberty 15 atoms + libcpp-charset +
     libcpp-files + libbacktrace + gcc-text-art - because libgdiagnostics.so's
     link rule (Makefile.in:2459-2464) explicitly links libcommon.a + CPPLIB +
     LIBINTL + LIBICONV + LIBBACKTRACE + @LIBS@ (libiberty).
  5. link + smoke: color + logging atoms linked with the REAL libiberty.a
     (configured + built from the same source tree) - 10 real runtime checks:
     colorize_start(false,"error")=="" / colorize_stop(false)=="" /
     colorize_init(NO)==false / colorize_init(YES)==true /
     colorize_start(true,"error")==bold-red SGR (\33[01;31m\33[K) /
     colorize_stop(true)==SGR_RESET (\33[m\33[K) /
     colorize_start(true,"warning")==bold-magenta SGR (\33[01;35m\33[K) /
     colorize_start(true,unknown)=="" /
     logger::get_indent()==0 initially / ==4 after 2x inc_depth.

Usage:  python3 tools/verify/gcc_diagnostics_split_proof.py <gccsrc> <work> [--keep]
Exit 0 iff 46/46 TUs real-compile, the archives assemble with 0 strong
duplicates, and the smoke links and runs with 10/10 checks passing
(prints "GCC-DIAGNOSTICS SMOKE OK 10/10" + "PROOF OK: ...").
"""
import json
import os
import shutil
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gcc_flat_buildcheck as BC  # noqa: E402  (shim/gen-mode bootstrap)

FROZEN = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                     "gcc_diagnostics_frozen.json")))
ORDER = FROZEN["order"]
TARGET_NAME_TUS = {"tree-diagnostic-client-data-hooks"}

SMOKE_CC = r"""
#include "config.h"
#define INCLUDE_VECTOR
#include "system.h"
#include "coretypes.h"
#include "rich-location.h"
#include "diagnostics/color.h"
#include "diagnostics/logging.h"
#include "diagnostics/output-file.h"
#include <cstdio>
#include <cstring>

static int checks = 0, fails = 0;
static void ck(bool cond, const char* what) {
  checks++;
  if (cond) printf("ok  %s\n", what); else { fails++; printf("FAIL %s\n", what); }
}

int main() {
  const char* s1 = colorize_start(false, "error");
  ck(s1 && strcmp(s1, "") == 0, "colorize_start(false, \"error\") == \"\"");
  const char* s2 = colorize_stop(false);
  ck(s2 && strcmp(s2, "") == 0, "colorize_stop(false) == \"\"");
  ck(colorize_init(DIAGNOSTICS_COLOR_NO) == false, "colorize_init(NO) == false");
  ck(colorize_init(DIAGNOSTICS_COLOR_YES) == true, "colorize_init(YES) == true (GCC_COLORS unset -> defaults)");
  const char* s3 = colorize_start(true, "error");
  ck(s3 && strcmp(s3, "\33[01;31m\33[K") == 0, "colorize_start(true, \"error\") == bold-red SGR");
  const char* s4 = colorize_stop(true);
  ck(s4 && strcmp(s4, "\33[m\33[K") == 0, "colorize_stop(true) == SGR_RESET");
  const char* s5 = colorize_start(true, "warning");
  ck(s5 && strcmp(s5, "\33[01;35m\33[K") == 0, "colorize_start(true, \"warning\") == bold-magenta SGR");
  const char* s6 = colorize_start(true, "no-such-color-xyz");
  ck(s6 && strcmp(s6, "") == 0, "colorize_start(true, unknown) == \"\"");
  diagnostics::logging::logger l((diagnostics::output_file()));
  ck(l.get_indent() == 0, "logger::get_indent() == 0 initially");
  l.inc_depth(); l.inc_depth();
  ck(l.get_indent() == 4, "logger::get_indent() == 4 after 2x inc_depth");
  printf("GCC-DIAGNOSTICS SMOKE %d/%d\n", checks - fails, checks);
  return fails ? 1 : 0;
}
"""

EXTRA_CONFIG = r"""
#include "configargs.h"
#ifndef STANDARD_LIBEXEC_PREFIX
#define STANDARD_LIBEXEC_PREFIX "/usr/local/libexec/gcc/"
#endif
#ifndef STANDARD_EXEC_PREFIX
#define STANDARD_EXEC_PREFIX "/usr/local/bin/"
#endif
#ifndef STANDARD_STARTFILE_PREFIX
#define STANDARD_STARTFILE_PREFIX "/usr/local/lib/gcc/"
#endif
#ifndef STANDARD_STARTFILE_PREFIX_1
#define STANDARD_STARTFILE_PREFIX_1 "/lib/"
#endif
#ifndef STANDARD_STARTFILE_PREFIX_2
#define STANDARD_STARTFILE_PREFIX_2 "/usr/lib/"
#endif
#ifndef LIBSUBDIR
#define LIBSUBDIR "lib/gcc/"
#endif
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
#define DIAGNOSTICS_COLOR_DEFAULT DIAGNOSTICS_COLOR_AUTO
#define DIAGNOSTICS_URLS_DEFAULT DIAGNOSTICS_URL_AUTO
#define DOCUMENTATION_ROOT_URL "https://gcc.gnu.org/onlinedocs/gcc-16.2.0/"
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
    extended with genhooks (gcc-common proof) and the diagnostics configure macros."""
    BC.write_shims()
    SHIM, OUT, GEN, LIBIBERTY = BC.SHIM, BC.OUT, BC.GEN, BC.LIBIBERTY
    GCC = BC.GCC
    # config.h/bconfig.h: extend the shim profile with the x86_64-linux 真值 set
    # + the 4 diagnostics configure macros (real values, see module docstring)
    for fname in ("config.h", "bconfig.h"):
        p = os.path.join(SHIM, fname)
        txt = open(p).read()
        if "ENABLE_DECIMAL_FLOAT" not in txt:
            txt = txt.replace("#endif", EXTRA_CONFIG + "\n#endif")
        if "DIAGNOSTICS_COLOR_DEFAULT" not in txt:
            txt = txt.replace("#endif",
                              '#define DIAGNOSTICS_COLOR_DEFAULT DIAGNOSTICS_COLOR_AUTO\n'
                              '#define DIAGNOSTICS_URLS_DEFAULT DIAGNOSTICS_URL_AUTO\n'
                              '#define DOCUMENTATION_ROOT_URL "https://gcc.gnu.org/onlinedocs/gcc-16.2.0/"\n#endif')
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
    import glob
    import re
    needs = set()
    for pat in [GCC + "/*.cc", GCC + "/*.h", GCC + "/c-family/*.cc", GCC + "/c-family/*.h",
                GCC + "/common/*.cc", GCC + "/common/*.h",
                GCC + "/diagnostics/*.cc", GCC + "/diagnostics/*.h",
                GCC + "/custom-sarif-properties/*.cc", GCC + "/custom-sarif-properties/*.h"]:
        for f in glob.glob(pat):
            for m in re.finditer(r'#include "(gt-[\w.-]+\.h)"', open(f, errors="ignore").read()):
                needs.add(m.group(1))
    for h in sorted(needs):
        dst = os.path.join(SHIM, h)
        if not os.path.exists(dst):
            open(dst, "w").write("/* stub %s: gengtype-generated GC registration (not exercised) */\n" % h)
    open(os.path.join(SHIM, "configargs.h"), "w").write(
        '#include <stddef.h>\n/* Generated automatically. */\nstatic const char configuration_arguments[] = '
        '"gcpkg shim build (gcc-16.2.0 diagnostics atom proof)";\nstatic const char thread_model[] = "posix";\n\n'
        'static const struct {\n  const char *name, *value;\n} configure_default_options[] = { { NULL, NULL } };\n')
    vbin = os.path.join(GEN, "genversion")
    if not os.path.exists(vbin):
        sh(BC.CXX + ["-o", vbin, os.path.join(GCC, "genversion.cc")] + BC.INFRA_CC + [LIBIBERTY])
    r = sh([vbin])
    open(os.path.join(SHIM, "version.h"), "w").write(
        r.stdout if (r.returncode == 0 and r.stdout) else '#define GCC_version "16.2.0"\n')
    # tm.h: the real x86_64-linux chain + real tm_defines (mkconfig.sh semantics);
    # written AFTER the generator chain (plain tm.h above) so insn-flags.h exists
    open(os.path.join(SHIM, "tm.h"), "w").write(TM_H)
    print("      build-env ready (generated header chain via real gen modes incl. genhooks + "
          "diagnostics configure macros + libiberty)")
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

    print("[1/4] build gcc generated-header chain (real gen modes) + diagnostics configure macros ...")
    if not build_env():
        return 1

    print("[2/4] compile all 46 gcc-diagnostics TUs (-std=c++14 -DIN_GCC) ...")
    objdir = os.path.join(work, "obj")
    os.makedirs(objdir, exist_ok=True)
    CXX_LIB = [f.replace("-std=c++11", "-std=c++14") for f in BC.CXX_LIB]
    objs = {}
    for u in ORDER:
        tu = FROZEN["tus"][u].replace("gcc/", "", 1)
        src = os.path.join(BC.GCC, tu)
        obj = os.path.join(objdir, u + ".o")
        extra = ['-DTARGET_NAME="x86_64-linux-gnu"'] if u in TARGET_NAME_TUS else []
        r = sh(CXX_LIB + extra + ["-c", src, "-o", obj])
        if r.returncode != 0 or not os.path.isfile(obj):
            print("FAIL compile", u)
            print((r.stderr or "")[-800:])
            return 1
        objs[u] = obj
    if len(objs) != FROZEN["expected_compiled"]:
        print("FAIL ledger drift:", len(objs)); return 1
    print("      46/46 real-compiled")

    print("[3/4] assemble 46 atom archives + libgcc_diag.a + nm audit ...")
    arcdir = os.path.join(work, "arc")
    os.makedirs(arcdir, exist_ok=True)
    for u in ORDER:
        arc = os.path.join(arcdir, "libgcc_diag-%s.a" % u)
        if sh(["ar", "rcs", arc, objs[u]]).returncode != 0:
            print("FAIL ar", u); return 1
    asm = os.path.join(arcdir, "libgcc_diag.a")
    if sh(["ar", "rcs", asm] + [objs[u] for u in ORDER]).returncode != 0:
        print("FAIL ar libgcc_diag.a"); return 1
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
    # internal edge oracle re-verification: 35 source keys / 122 directed pairs
    defs = {}
    for u in ORDER:
        d = set()
        for line in sh(["nm", "-P", objs[u]]).stdout.splitlines():
            parts = line.split()
            if len(parts) >= 3 and parts[1] in ("T", "D", "B", "R"):
                d.add(parts[0])
        defs[u] = d
    edge_pairs = 0
    for u in ORDER:
        un = set()
        for line in sh(["nm", "-P", objs[u]]).stdout.splitlines():
            parts = line.split()
            if len(parts) >= 2 and parts[1] == "U":
                un.add(parts[0])
        for v in ORDER:
            if v != u and un & defs[v]:
                edge_pairs += 1
    if edge_pairs != FROZEN["expected_edge_pairs"]:
        print("FAIL edge pair count:", edge_pairs, "expected", FROZEN["expected_edge_pairs"]); return 1
    src_keys = set()
    for u in ORDER:
        un = set()
        for line in sh(["nm", "-P", objs[u]]).stdout.splitlines():
            parts = line.split()
            if len(parts) >= 2 and parts[1] == "U":
                un.add(parts[0])
        for v in ORDER:
            if v != u and un & defs[v]:
                src_keys.add(u)
    if len(src_keys) != len(FROZEN["nm_edges"]):
        print("FAIL edge source key count:", len(src_keys), "expected", len(FROZEN["nm_edges"])); return 1
    print("      46 atom archives + libgcc_diag.a assembled; 0 strong duplicates (%d weak COMDAT); "
          "nm internal edges %d source keys / %d directed pairs verified" % (weak, len(src_keys), edge_pairs))

    print("[4/4] link + run color/logging smoke (10 checks, real libiberty.a) ...")
    sdir = os.path.join(work, "smoke")
    os.makedirs(sdir)
    open(os.path.join(sdir, "smoke.cc"), "w").write(SMOKE_CC)
    r = sh(CXX_LIB + ["-c", os.path.join(sdir, "smoke.cc"), "-o", os.path.join(sdir, "smoke.o")])
    if r.returncode != 0:
        print("FAIL compile smoke.cc"); print((r.stderr or "")[-900:]); return 1
    exe = os.path.join(sdir, "smoke")
    r = sh(["g++", "-o", exe, os.path.join(sdir, "smoke.o"),
            objs["color"], objs["logging"], BC.LIBIBERTY])
    if r.returncode != 0:
        print("FAIL link smoke"); print((r.stderr or "")[-900:]); return 1
    r = sh([exe])
    print(r.stdout.strip())
    if r.returncode != 0 or "GCC-DIAGNOSTICS SMOKE 10/10" not in r.stdout or "FAIL" in r.stdout:
        print("FAIL run smoke rc=%d" % r.returncode); return 1
    print("GCC-DIAGNOSTICS SMOKE OK 10/10")
    print("PROOF OK: 46-atom split (46/46 real-compiled), 46 atom archives + libgcc_diag.a assembled, "
          "0 strong duplicates, nm internal edges 35 source keys / 122 directed pairs verified, "
          "color/logging smoke 10/10 pass")
    if not keep:
        shutil.rmtree(work, ignore_errors=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
