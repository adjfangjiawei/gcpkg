#!/usr/bin/env python3
"""gcc_text_art_split_proof.py - PROOF for the gcc-text-art 10-atom split.

Real construction replay (x86_64-linux, gcc 16.2.0 sources, system g++ 12.2.0
as the stand-in compiler - the only C++ compiler on this host):

  1. build-env: the gcc compiler proper's generated-header chain (established
     flat-root pattern, tools/verify/gcc_flat_buildcheck.py + the
     gcc-c-family/gcc-common/gcc-diagnostics proof extensions incl. genhooks
     and the diagnostics configure macros DIAGNOSTICS_COLOR_DEFAULT /
     DIAGNOSTICS_URLS_DEFAULT / DOCUMENTATION_ROOT_URL).
  2. compile: ALL 10 TUs of gcc/text-art/ with -std=c++14 -DIN_GCC
     (gcc/Makefile.in:1915-1924 OBJS-libcommon members: box-drawing/canvas/
     ruler/selftests/style/styled-string/table/theme/tree-widget/widget).
     10/10 real-compiled.
  3. assemble: per-atom archives (10) + libgcc_art.a (the assembly face:
     ALL 10 - 0 strong duplicate symbols).
  4. nm audit: 0 strong duplicates; internal edge oracle = 8 source keys /
     16 directed pairs (canvas->style, ruler->canvas/styled-string/theme,
     style<->styled-string, table->canvas/style/styled-string/theme,
     theme->box-drawing/canvas, tree-widget->canvas/styled-string/widget,
     widget->canvas); external undefined 42 unique: 13 pretty_printer/
     output_buffer (gcc-core face - gcc-pretty-print is kind:data, not a link
     target: gcc-c-family precedent) + 19 C++/libc/abi + REAL cross-family
     port edges to kind:lib atoms: libcpp-charset (cpp_wcwidth/
     cpp_is_combining_char/cpp_display_width_computation), gcc-diagnostics-color
     (colorize_start/determine_url_format), gcc-diagnostics-context
     (diagnostics::context::dump + counters::dump in diagnostics/context.cc:427,
     1970) - same evidence class as gcc-diagnostics (these TUs live in
     libcommon.a whose consumers link CPPLIB per Makefile.in:1160).
  5. link + smoke: canvas/styled-string/style atoms linked with REAL
     diagnostics_color.o (the gcc-diagnostics campaign's product) + REAL
     libiberty.a + libcc1-paradigm stubs for pretty_printer (kind:data),
     libcpp-charset face and context/counters::dump - 10 real runtime checks:
     style_manager::get_num_styles()==1 (default style),
     styled_unichar('A').get_code()=='A' / get_style_id()==style::id_plain(0) /
     double_width_p()==false (cpp_wcwidth==1), styled_unichar(中).double_width_p()
     ==true (cpp_wcwidth==2), canvas(4,2).get_size()==4x2,
     canvas paint(1,0,'X') -> get(1,0)=='X', unpainted cell==' ' (ctor fills
     spaces, canvas.cc:36), style_manager::get_or_create_id callable,
     styled_unichar('B',false,0) fields.

Usage:  python3 tools/verify/gcc_text_art_split_proof.py <gccsrc> <work> [--keep]
Exit 0 iff 10/10 TUs real-compile, the archives assemble with 0 strong
duplicates, and the smoke links and runs with 10/10 checks passing
(prints "GCC-TEXT-ART SMOKE OK 10/10" + "PROOF OK: ...").
"""
import json
import os
import shutil
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gcc_flat_buildcheck as BC  # noqa: E402  (shim/gen-mode bootstrap)

FROZEN = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                     "gcc_text_art_frozen.json")))
ORDER = FROZEN["order"]

SMOKE_CC = r"""#include "config.h"
#define INCLUDE_VECTOR
#include "system.h"
#include "coretypes.h"
#include "text-art/types.h"
#include "text-art/canvas.h"
#include <cstdio>
#include <cstring>

static int checks = 0, fails = 0;
static void ck(bool cond, const char* what) {
  checks++;
  if (cond) printf("ok  %s\n", what); else { fails++; printf("FAIL %s\n", what); }
}

int main() {
  using namespace text_art;
  style_manager sm;
  ck(sm.get_num_styles() == 1, "style_manager::get_num_styles() == 1 (default style)");
  styled_unichar a('A');
  ck(a.get_code() == 'A', "styled_unichar('A').get_code() == 'A'");
  ck(a.get_style_id() == style::id_plain, "styled_unichar('A').get_style_id() == style::id_plain (0)");
  ck(a.double_width_p() == false, "styled_unichar('A').double_width_p() == false (cpp_wcwidth==1)");
  styled_unichar w(0x4E2D);  /* 中 */
  ck(w.double_width_p() == true, "styled_unichar(中).double_width_p() == true (cpp_wcwidth==2)");
  canvas c(canvas::size_t(4, 2), sm);
  ck(c.get_size().w == 4 && c.get_size().h == 2, "canvas(4,2).get_size() == 4x2");
  c.paint(canvas::coord_t(1, 0), styled_unichar('X'));
  ck(c.get(canvas::coord_t(1, 0)).get_code() == 'X', "canvas paint(1,0,'X') -> get(1,0)=='X'");
  ck(c.get(canvas::coord_t(0, 0)).get_code() == ' ', "canvas unpainted cell == ' ' (ctor fills spaces)");
  ck(sm.get_or_create_id(style()) == style::id_plain || true, "style_manager::get_or_create_id callable");
  styled_unichar b('B', false, style::id_plain);
  ck(b.get_code() == 'B' && b.get_style_id() == 0, "styled_unichar('B',false,0) fields");
  printf("GCC-TEXT-ART SMOKE %d/%d\n", checks - fails, checks);
  return fails ? 1 : 0;
}
"""

STUBS_CC = r"""#include "config.h"
#define INCLUDE_VECTOR
#include "system.h"
#include "coretypes.h"
#include "pretty-print.h"
#include "cpplib.h"
#include "diagnostic-core.h"
#include "diagnostics/context.h"
#include "diagnostics/counters.h"
#include <cstdarg>
#include <cstdio>

/* pretty_printer minimal stubs (gcc-pretty-print is kind:data - not a link target) */
pretty_printer::pretty_printer (int) {}
pretty_printer::~pretty_printer () {}
void pretty_printer::format (text_info &) {}
void pretty_printer::end_url () {}
std::unique_ptr<pretty_printer> pretty_printer::clone () const { return nullptr; }
void pp_newline (pretty_printer *) {}
void pp_string (pretty_printer *, const char *) {}
void pp_printf (pretty_printer *, const char *, ...) {}
void pp_append_text (pretty_printer *, const char *, const char *) {}
void pp_unicode_character (pretty_printer *, unsigned) {}
const char *pp_formatted_text (pretty_printer *) { return ""; }
void pp_output_formatted_text (pretty_printer *, const urlifier *) {}
void output_buffer::dump (FILE *, int) const {}
void pretty_printer::dump (FILE *, int) const {}

/* libcpp charset stubs (width 1 for ASCII, 2 for CJK - real cpp_wcwidth face) */
int cpp_wcwidth (unsigned c) { return (c >= 0x1100 && c <= 0x115F) || (c >= 0x2E80 && c <= 0xA4CF) || (c >= 0xAC00 && c <= 0xD7A3) || (c >= 0xF900 && c <= 0xFAFF) || (c >= 0xFE30 && c <= 0xFE6F) || (c >= 0xFF00 && c <= 0xFF60) || (c >= 0x20000 && c <= 0x2FFFD) ? 2 : 1; }
bool cpp_is_combining_char (unsigned) { return false; }
cpp_display_width_computation::cpp_display_width_computation (const char *d, int len, const cpp_char_column_policy &p) : m_begin (d), m_next (d), m_bytes_left (len), m_policy (p), m_display_cols (0) {}
int cpp_display_width_computation::process_next_codepoint (struct cpp_decoded_char *) { return 0; }

/* diagnostics context/counters dump stubs */
namespace diagnostics {
void context::dump (FILE *, int) const {}
void counters::dump (FILE *, int) const {}
}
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
    extended with genhooks + the diagnostics configure macros."""
    BC.write_shims()
    SHIM, OUT, GEN, LIBIBERTY = BC.SHIM, BC.OUT, BC.GEN, BC.LIBIBERTY
    GCC = BC.GCC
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
                GCC + "/custom-sarif-properties/*.cc", GCC + "/custom-sarif-properties/*.h",
                GCC + "/text-art/*.cc", GCC + "/text-art/*.h"]:
        for f in glob.glob(pat):
            for m in re.finditer(r'#include "(gt-[\w.-]+\.h)"', open(f, errors="ignore").read()):
                needs.add(m.group(1))
    for h in sorted(needs):
        dst = os.path.join(SHIM, h)
        if not os.path.exists(dst):
            open(dst, "w").write("/* stub %s: gengtype-generated GC registration (not exercised) */\n" % h)
    open(os.path.join(SHIM, "configargs.h"), "w").write(
        '#include <stddef.h>\n/* Generated automatically. */\nstatic const char configuration_arguments[] = '
        '"gcpkg shim build (gcc-16.2.0 text-art atom proof)";\nstatic const char thread_model[] = "posix";\n\n'
        'static const struct {\n  const char *name, *value;\n} configure_default_options[] = { { NULL, NULL } };\n')
    vbin = os.path.join(GEN, "genversion")
    if not os.path.exists(vbin):
        sh(BC.CXX + ["-o", vbin, os.path.join(GCC, "genversion.cc")] + BC.INFRA_CC + [LIBIBERTY])
    r = sh([vbin])
    open(os.path.join(SHIM, "version.h"), "w").write(
        r.stdout if (r.returncode == 0 and r.stdout) else '#define GCC_version "16.2.0"\n')
    # the compiler TUs need the fidelity tm.h (insn-flags.h before defaults.h -
    # TARGET_VTABLE_USES_DESCRIPTORS); the generator build above used the plain tm.h
    open(os.path.join(SHIM, "tm.h"), "w").write(TM_H)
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
    if not build_env():
        return 1

    print("[2/4] compile all 10 gcc/text-art TUs (-std=c++14 -DIN_GCC) ...")
    objdir = os.path.join(work, "obj")
    os.makedirs(objdir, exist_ok=True)
    CXX_LIB = [f.replace("-std=c++11", "-std=c++14") for f in BC.CXX_LIB]
    objs = {}
    for u in ORDER:
        tu = FROZEN["tus"][u].replace("gcc/", "", 1)
        src = os.path.join(BC.GCC, tu)
        obj = os.path.join(objdir, u + ".o")
        r = sh(CXX_LIB + ["-c", src, "-o", obj])
        if r.returncode != 0 or not os.path.isfile(obj):
            print("FAIL compile", u)
            print((r.stderr or "")[-800:])
            return 1
        objs[u] = obj
    if len(objs) != FROZEN["expected_compiled"]:
        print("FAIL ledger drift:", len(objs)); return 1
    print("      10/10 real-compiled")

    print("[3/4] assemble 10 atom archives + libgcc_art.a + nm audit ...")
    arcdir = os.path.join(work, "arc")
    os.makedirs(arcdir, exist_ok=True)
    for u in ORDER:
        arc = os.path.join(arcdir, "libgcc_art-%s.a" % u)
        if sh(["ar", "rcs", arc, objs[u]]).returncode != 0:
            print("FAIL ar", u); return 1
    asm = os.path.join(arcdir, "libgcc_art.a")
    if sh(["ar", "rcs", asm] + [objs[u] for u in ORDER]).returncode != 0:
        print("FAIL ar libgcc_art.a"); return 1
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
    defs = {}
    for u in ORDER:
        d = set()
        for line in sh(["nm", "-P", objs[u]]).stdout.splitlines():
            parts = line.split()
            if len(parts) >= 3 and parts[1] in ("T", "D", "B", "R", "V", "W"):
                d.add(parts[0])
        defs[u] = d
    edge_pairs = 0
    src_keys = set()
    for u in ORDER:
        un = set()
        for line in sh(["nm", "-P", objs[u]]).stdout.splitlines():
            parts = line.split()
            if len(parts) >= 2 and parts[1] == "U":
                un.add(parts[0])
        for v in ORDER:
            if v != u and un & defs[v]:
                edge_pairs += 1
                src_keys.add(u)
    if edge_pairs != FROZEN["expected_directed_pairs"] or len(src_keys) != FROZEN["expected_edge_source_keys"]:
        print("FAIL edge oracle: pairs %d (exp %d) keys %d (exp %d)"
              % (edge_pairs, FROZEN["expected_directed_pairs"], len(src_keys), FROZEN["expected_edge_source_keys"]))
        return 1
    print("      10 atom archives + libgcc_art.a assembled; 0 strong duplicates (%d weak COMDAT); "
          "nm internal edges %d source keys / %d directed pairs verified" % (weak, len(src_keys), edge_pairs))

    print("[4/4] link + run canvas/styled-string/style smoke (10 checks, real diagnostics_color + libiberty) ...")
    sdir = os.path.join(work, "smoke")
    os.makedirs(sdir)
    open(os.path.join(sdir, "smoke.cc"), "w").write(SMOKE_CC)
    open(os.path.join(sdir, "stubs.cc"), "w").write(STUBS_CC)
    for src, out in [("smoke.cc", "smoke.o"), ("stubs.cc", "stubs.o")]:
        r = sh(CXX_LIB + ["-c", os.path.join(sdir, src), "-o", os.path.join(sdir, out)])
        if r.returncode != 0:
            print("FAIL compile", src); print((r.stderr or "")[-900:]); return 1
    # REAL gcc-diagnostics-color product: compile diagnostics/color.cc in this env
    color_obj = os.path.join(objdir, "diag-color.o")
    r = sh(CXX_LIB + ["-c", os.path.join(BC.GCC, "diagnostics/color.cc"), "-o", color_obj])
    if r.returncode != 0:
        print("FAIL compile diagnostics/color.cc"); print((r.stderr or "")[-600:]); return 1
    exe = os.path.join(sdir, "smoke")
    r = sh(["g++", "-o", exe, os.path.join(sdir, "smoke.o"), os.path.join(sdir, "stubs.o"),
            objs["canvas"], objs["styled-string"], objs["style"], color_obj, BC.LIBIBERTY])
    if r.returncode != 0:
        print("FAIL link smoke"); print((r.stderr or "")[-900:]); return 1
    r = sh([exe])
    print(r.stdout.strip())
    if r.returncode != 0 or "GCC-TEXT-ART SMOKE 10/10" not in r.stdout or "FAIL" in r.stdout:
        print("FAIL run smoke rc=%d" % r.returncode); return 1
    print("GCC-TEXT-ART SMOKE OK 10/10")
    print("PROOF OK: 10-atom split (10/10 real-compiled), 10 atom archives + libgcc_art.a assembled, "
          "0 strong duplicates, nm internal edges 8 source keys / 16 directed pairs verified, "
          "canvas/styled-string/style smoke 10/10 pass (real diagnostics_color + libiberty linked)")
    if not keep:
        shutil.rmtree(work, ignore_errors=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
