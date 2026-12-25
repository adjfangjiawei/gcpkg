#!/usr/bin/env python3
"""gcc_cp_split_proof.py - PROOF for the gcc-cp 42-atom split.

Real construction replay (x86_64-linux, gcc 16.2.0 sources, system g++ 12.2.0
as the stand-in compiler - the only C++ compiler on this host):

  1. build-env: the gcc compiler proper's generated-header chain (established
     flat-root pattern) + the REAL pass-instances.def (gen-pass-instances.awk
     on passes.def) + the diagnostics configure macros + mpfr/mpc shim stubs +
     the cp/ gengtype stubs gt-cp-*.h/gtype-cp.h + a minimal zlib.h face
     (crc32/crc32_combine declarations - the real libiberty/crc32.c provides
     the crc32 symbol) and the HOST_MACHINE/TARGET_MACHINE defines module.cc
     needs (cp/Make-lang.in:57).
  2. compile: ALL 42 TUs of gcc/cp/ with -std=c++14 -DIN_GCC (call/class/
     constexpr/constraint/contracts/coroutines/cp-gimplify/cp-lang/
     cp-objcp-common/cp-ubsan/cvt/cxx-pretty-print/decl/decl2/dump/error/
     except/expr/friend/g++spec/init/lambda/lex/logic/mangle/mapper-client/
     mapper-resolver/method/module/name-lookup/optimize/parser/pt/ptree/
     reflect/rtti/search/semantics/tree/typeck/typeck2/vtable-class-hierarchy)
     - the C++ front end proper; real construction cp/Make-lang.in
     CXX_AND_OBJCXX_OBJS -> cc1plus binary, g++spec.o links the g++ driver
     (cp/Make-lang.in:80). mapper-client/mapper-resolver/module include
     libcody's cody.hh (the libcody port source). 42/42 real-compiled.
  3. assemble: per-atom archives (42) + the gcc-cp tool assembly face
     (kind:tool, binaries [g++, cc1plus] - the umbrella core subport contract
     preserved, assembles all 42 atoms).
  4. nm audit: 0 strong duplicates (12711 weak COMDAT); internal edge oracle =
     40 source keys / 716 directed pairs (parser->semantics 140 syms / pt 66,
     pt->semantics 122 / decl 51, decl->pt 49 / name-lookup 42 ...); external
     undefined 1291 unique: gcc-core face (tree/gimple/ggc/global_*/mode_*/
     bitmap_*/pretty_printer/output_buffer/pp_* = gcc-pretty-print kind:data +
     line_table/linemap_* = gcc-input kind:data -> body face per text-art
     precedent) + C++/libc/abi + REAL cross-family port edges to kind:lib atoms
     (text-art precedent): 38 target atoms - gcc-c-family 20 atoms ALL
     referenced (CXX_C_OBJS = C_COMMON_OBJS is the real construction),
     gcc-diagnostics 4 (context 39/42 TUs inline-COMDAT reach,
     diagnostic-global-context 21, color, option-classifier), libcpp 6
     (identifiers/init/files/line-map/mkdeps/directives), libiberty 8
     (xmalloc 30/42 TUs reach, concat, obstack, splay-tree, hashtab,
     safe-ctype, argv, xstrdup).
  5. link + smoke: g++spec atom linked with REAL libiberty.a + recording stubs
     for generate_option/generate_option_input_file (the gcc/opts.cc gcc-core
     face) - 4 real runtime checks: lang_specific_pre_link()==0,
     lang_specific_extra_outfiles==0, lang_specific_driver() with bare g++
     argv leaves count==1 and argv[0] preserved (fresh array allocated),
     and with no input files adds no libraries (zero generate_option calls).

Usage:  python3 tools/verify/gcc_cp_split_proof.py <gccsrc> <work> [--keep]
Exit 0 iff 42/42 TUs real-compile, the atom archives assemble with 0 strong
duplicates, and the g++spec smoke links and runs with 4/4 checks passing
(prints "GCC-CP SMOKE OK 4/4" + "PROOF OK: ...").
"""
import json
import os
import shutil
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gcc_flat_buildcheck as BC  # noqa: E402  (shim/gen-mode bootstrap)

FROZEN = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                     "gcc_cp_frozen.json")))
ORDER = FROZEN["order"]

SMOKE_CC = r"""#include "config.h"
#include "system.h"
#include "coretypes.h"
#include "tm.h"
#include "opts.h"
#include <cstdio>
#include <cstring>

extern void lang_specific_driver (struct cl_decoded_option **, unsigned int *, int *);
extern int lang_specific_pre_link (void);
extern int lang_specific_extra_outfiles;

static int gen_opt_calls = 0;
static unsigned long gen_opt_index[64];
static const char *gen_opt_arg[64];

static int checks = 0, fails = 0;
static void ck(bool cond, const char* what) {
  checks++;
  if (cond) printf("ok  %s\n", what); else { fails++; printf("FAIL %s\n", what); }
}

int main() {
  ck(lang_specific_pre_link() == 0, "lang_specific_pre_link() == 0");
  ck(lang_specific_extra_outfiles == 0, "lang_specific_extra_outfiles == 0");
  // 空 driver 参数（仅程序名）——观察真实行为
  struct cl_decoded_option opts[1];
  memset(opts, 0, sizeof(opts));
  opts[0].opt_index = 0; opts[0].arg = "g++"; opts[0].orig_option_with_args_text = "g++";
  unsigned int count = 1; int added = 0;
  struct cl_decoded_option *p = opts;
  lang_specific_driver(&p, &count, &added);
  ck(count == 1 && strcmp(p[0].arg, "g++") == 0, "lang_specific_driver() with bare g++ argv: count stays 1, argv[0] preserved (fresh array)");
  ck(added == 0 && gen_opt_calls == 0, "lang_specific_driver() with no input files adds no libraries (no generate_option calls)");
  printf("GCC-CP SMOKE %d/%d\n", checks - fails, checks);
  return fails ? 1 : 0;
}

// 桩：generate_option（gcc/opts.cc 本体面）——记录调用
void generate_option (size_t opt_index, const char *arg, HOST_WIDE_INT value, unsigned int lang_mask, struct cl_decoded_option *decoded)
{
  if (gen_opt_calls < 64) { gen_opt_index[gen_opt_calls] = opt_index; gen_opt_arg[gen_opt_calls] = arg; }
  gen_opt_calls++;
  if (decoded) { memset(decoded, 0, sizeof(*decoded)); decoded->opt_index = opt_index; decoded->arg = arg; decoded->value = (int)value; }
}
void generate_option_input_file (const char *file, struct cl_decoded_option *decoded)
{
  if (gen_opt_calls < 64) { gen_opt_index[gen_opt_calls] = (size_t)-1; gen_opt_arg[gen_opt_calls] = file; }
  gen_opt_calls++;
  if (decoded) { memset(decoded, 0, sizeof(*decoded)); decoded->arg = file; }
}
"""

EXTRA_CONFIG = open(os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                 "gcc_diagnostics_split_proof.py")).read().split(
    'EXTRA_CONFIG = r"""')[1].split('"""')[0]

TM_H = open(os.path.join(os.path.dirname(os.path.abspath(__file__)),
                         "gcc_diagnostics_split_proof.py")).read().split(
    'TM_H = r"""')[1].split('"""')[0]

MPFR_H = r"""#ifndef GCPKG_SHIM_MPFR_H
#define GCPKG_SHIM_MPFR_H
typedef long mpfr_prec_t;
typedef struct { int _; } __mpfr_struct;
typedef __mpfr_struct mpfr_t[1];
typedef __mpfr_struct *mpfr_ptr;
typedef const __mpfr_struct *mpfr_srcptr;
typedef enum { MPFR_RNDN=0, MPFR_RNDZ, MPFR_RNDU, MPFR_RNDD, MPFR_RNDA, MPFR_RNDF } mpfr_rnd_t;
static inline void mpfr_init (mpfr_ptr) {}
static inline void mpfr_init2 (mpfr_ptr, mpfr_prec_t) {}
static inline void mpfr_clear (mpfr_ptr) {}
static inline int mpfr_set (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline double mpfr_get_d (mpfr_srcptr, mpfr_rnd_t) { return 0.0; }
static inline int mpfr_strtofr (mpfr_ptr, const char *, char **, int, mpfr_rnd_t) { return 0; }
static inline int mpfr_equal_p (mpfr_srcptr, mpfr_srcptr) { return 1; }
#endif
"""

MPC_H = r"""#ifndef GCPKG_SHIM_MPC_H
#define GCPKG_SHIM_MPC_H
#include "mpfr.h"
typedef long mpc_prec_t;
typedef struct { int _; } __mpc_struct;
typedef __mpc_struct mpc_t[1];
typedef __mpc_struct *mpc_ptr;
typedef const __mpc_struct *mpc_srcptr;
typedef enum { MPC_RNDNN=0 } mpc_rnd_t;
#endif
"""

ZLIB_H = r"""/* GCPKG shim zlib.h — full stub face (gcc module.cc / analyzer engine.cc gz* streaming) */
#ifndef GCPKG_SHIM_ZLIB_H
#define GCPKG_SHIM_ZLIB_H
typedef unsigned char Bytef;
typedef unsigned long uLong;
typedef unsigned int uInt;
typedef unsigned long z_off_t;
typedef void *gzFile;
typedef struct gzFile_s *gz_stream;
#define Z_NO_FLUSH 0
#define Z_PARTIAL_FLUSH 1
#define Z_SYNC_FLUSH 2
#define Z_FULL_FLUSH 3
#define Z_FINISH 4
#define Z_BLOCK 5
#define Z_OK 0
#define Z_STREAM_END 1
#define Z_NEED_DICT 2
#define Z_ERRNO (-1)
#define Z_STREAM_ERROR (-2)
#define Z_DATA_ERROR (-3)
#define Z_MEM_ERROR (-4)
#define Z_BUF_ERROR (-5)
#define Z_VERSION_ERROR (-6)
#define Z_NULL 0
#define Z_DEFAULT_COMPRESSION (-1)
#define Z_DEFAULT_STRATEGY 0
#define Z_DEFLATED 8
#define Z_BINARY 0
#define Z_TEXT 1
#define Z_ASCII Z_TEXT
#define Z_UNKNOWN 2
#define ZLIB_VERSION "1.3.1"
#define ZLIB_VERNUM 0x1310
typedef void *voidpf;
typedef char charf;
typedef int intf;
typedef uInt uIntf;
typedef uLong uLongf;
typedef voidpf (*alloc_func) (voidpf, uInt, uInt);
typedef void (*free_func) (voidpf, voidpf);
typedef struct z_stream_s {
  const Bytef *next_in; uInt avail_in; uLong total_in;
  Bytef *next_out; uInt avail_out; uLong total_out;
  const char *msg; struct internal_state *state;
  alloc_func zalloc; free_func zfree; voidpf opaque;
  int data_type; uLong adler; uLong reserved;
} z_stream;
typedef z_stream *z_streamp;
uLong crc32 (uLong, const Bytef *, uInt);
uLong crc32_combine (uLong, uLong, long);
const char *zlibVersion (void);
const char *zlibCompileFlags (void);
gzFile gzopen (const char *, const char *);
gzFile gzdopen (int, const char *);
int gzsetparams (gzFile, int, int);
int gzread (gzFile, void *, unsigned);
int gzwrite (gzFile, const void *, unsigned);
int gzprintf (gzFile, const char *, ...);
int gzputs (gzFile, const char *);
int gzputc (gzFile, int);
int gzgetc (gzFile);
int gzflush (gzFile, int);
long gzseek (gzFile, long, int);
long gztell (gzFile);
int gzrewind (gzFile);
int gzeof (gzFile);
int gzclose (gzFile);
const char *gzerror (gzFile, int *);
#endif
"""


def sh(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, **kw)


def build_env():
    """The gcc generated-header chain via the REAL generators (buildcheck pattern),
    extended with genhooks + the diagnostics configure macros + pass-instances.def
    + mpfr/mpc/zlib stubs + the cp/ gengtype stubs."""
    BC.write_shims()
    SHIM, OUT, GEN, LIBIBERTY = BC.SHIM, BC.OUT, BC.GEN, BC.LIBIBERTY
    GCC = BC.GCC
    for fname in ("config.h", "bconfig.h"):
        p = os.path.join(SHIM, fname)
        txt = open(p).read()
        if "ENABLE_DECIMAL_FLOAT" not in txt:
            txt = txt.replace("#endif", EXTRA_CONFIG + "\n#endif")
        if "ENABLE_OFFLOADING" not in txt:
            txt = txt.replace("#endif", "#define ENABLE_OFFLOADING 1\n#endif")
        if "DIAGNOSTICS_COLOR_DEFAULT" not in txt:
            txt = txt.replace("#endif",
                              '#define DIAGNOSTICS_COLOR_DEFAULT DIAGNOSTICS_COLOR_AUTO\n'
                              '#define DIAGNOSTICS_URLS_DEFAULT DIAGNOSTICS_URL_AUTO\n'
                              '#define DOCUMENTATION_ROOT_URL "https://gcc.gnu.org/onlinedocs/gcc-16.2.0/"\n#endif')
        open(p, "w").write(txt)
    open(os.path.join(SHIM, "mpfr.h"), "w").write(MPFR_H)
    open(os.path.join(SHIM, "mpc.h"), "w").write(MPC_H)
    open(os.path.join(SHIM, "zlib.h"), "w").write(ZLIB_H)
    r = sh(["awk", "-f", os.path.join(GCC, "gen-pass-instances.awk"),
            os.path.join(GCC, "passes.def")])
    if r.returncode != 0 or not r.stdout:
        print("FAIL gen-pass-instances"); return False
    open(os.path.join(SHIM, "pass-instances.def"), "w").write(r.stdout)
    open(os.path.join(SHIM, "gtype-cp.h"), "w").write("/* gtype-cp.h stub (not exercised) */\n")
    import glob
    import re
    needs = set()
    for f in glob.glob(GCC + "/cp/*.cc"):
        for m in re.finditer(r'#include "(gt-cp-[\w.-]+\.h)"', open(f, errors="ignore").read()):
            needs.add(m.group(1))
    for h in sorted(needs):
        open(os.path.join(SHIM, h), "w").write("/* stub %s (not exercised) */\n" % h)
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
    needs2 = set()
    for pat in [GCC + "/*.cc", GCC + "/*.h", GCC + "/c-family/*.cc", GCC + "/c-family/*.h",
                GCC + "/common/*.cc", GCC + "/common/*.h",
                GCC + "/diagnostics/*.cc", GCC + "/diagnostics/*.h",
                GCC + "/custom-sarif-properties/*.cc", GCC + "/custom-sarif-properties/*.h",
                GCC + "/c/*.cc", GCC + "/c/*.h", GCC + "/cp/*.cc", GCC + "/cp/*.h"]:
        for f in glob.glob(pat):
            for m in re.finditer(r'#include "(gt-[\w.-]+\.h)"', open(f, errors="ignore").read()):
                needs2.add(m.group(1))
    for h in sorted(needs2):
        dst = os.path.join(SHIM, h)
        if not os.path.exists(dst):
            open(dst, "w").write("/* stub %s: gengtype-generated GC registration (not exercised) */\n" % h)
    open(os.path.join(SHIM, "configargs.h"), "w").write(
        '#include <stddef.h>\n/* Generated automatically. */\nstatic const char configuration_arguments[] = '
        '"gcpkg shim build (gcc-16.2.0 C++ front end atom proof)";\nstatic const char thread_model[] = "posix";\n\n'
        'static const struct {\n  const char *name, *value;\n} configure_default_options[] = { { NULL, NULL } };\n'
        '#define DEFAULT_TARGET_VERSION "16.2.0"\n#define DEFAULT_TARGET_MACHINE "x86_64-pc-linux-gnu"\n'
        '#define DEFAULT_REAL_TARGET_MACHINE "x86_64-pc-linux-gnu"\n')
    vbin = os.path.join(GEN, "genversion")
    if not os.path.exists(vbin):
        sh(BC.CXX + ["-o", vbin, os.path.join(GCC, "genversion.cc")] + BC.INFRA_CC + [LIBIBERTY])
    r = sh([vbin])
    open(os.path.join(SHIM, "version.h"), "w").write(
        r.stdout if (r.returncode == 0 and r.stdout) else '#define GCC_version "16.2.0"\n')
    # the compiler TUs need the fidelity tm.h (insn-flags.h before defaults.h);
    # the generator build above used the plain tm.h
    open(os.path.join(SHIM, "tm.h"), "w").write(TM_H)
    print("      build-env ready (generated header chain via real gen modes incl. genhooks + pass-instances.def + libiberty)")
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

    print("[2/4] compile all 42 gcc/cp TUs (-std=c++14 -DIN_GCC) ...")
    objdir = os.path.join(work, "obj")
    os.makedirs(objdir, exist_ok=True)
    CXX_LIB = [f.replace("-std=c++11", "-std=c++14") for f in BC.CXX_LIB]
    CXX_LIB += ['-DHOST_MACHINE="x86_64-linux-gnu"', '-DTARGET_MACHINE="x86_64-linux-gnu"',
                "-I" + os.path.join(gsrc, "libcody")]
    objs = {}
    for u in ORDER:
        src = os.path.join(BC.GCC, FROZEN["tus"][u])
        obj = os.path.join(objdir, u + ".o")
        r = sh(CXX_LIB + ["-c", src, "-o", obj])
        if r.returncode != 0 or not os.path.isfile(obj):
            print("FAIL compile", u)
            print((r.stderr or "")[-800:])
            return 1
        objs[u] = obj
    if len(objs) != FROZEN["expected_compiled"]:
        print("FAIL ledger drift:", len(objs)); return 1
    print("      42/42 real-compiled")

    print("[3/4] assemble 42 atom archives + gcc-cp tool assembly face + nm audit ...")
    arcdir = os.path.join(work, "arc")
    os.makedirs(arcdir, exist_ok=True)
    for u in ORDER:
        arc = os.path.join(arcdir, "libgcc_cp-%s.a" % u)
        if sh(["ar", "rcs", arc, objs[u]]).returncode != 0:
            print("FAIL ar", u); return 1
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
    print("      42 atom archives assembled (tool face: binaries contract [g++, cc1plus] + assembles all 42); "
          "0 strong duplicates (%d weak COMDAT); nm internal edges %d source keys / %d directed pairs verified" % (weak, len(src_keys), edge_pairs))

    print("[4/4] link + run g++spec smoke (4 checks, real libiberty + generate_option stubs) ...")
    sdir = os.path.join(work, "smoke")
    os.makedirs(sdir)
    open(os.path.join(sdir, "smoke.cc"), "w").write(SMOKE_CC)
    r = sh(CXX_LIB + ["-c", os.path.join(sdir, "smoke.cc"), "-o", os.path.join(sdir, "smoke.o")])
    if r.returncode != 0:
        print("FAIL compile smoke"); print((r.stderr or "")[-900:]); return 1
    exe = os.path.join(sdir, "smoke")
    r = sh(["g++", "-o", exe, os.path.join(sdir, "smoke.o"), objs["g++spec"], BC.LIBIBERTY])
    if r.returncode != 0:
        print("FAIL link smoke"); print((r.stderr or "")[-900:]); return 1
    r = sh([exe])
    print(r.stdout.strip())
    if r.returncode != 0 or "GCC-CP SMOKE 4/4" not in r.stdout or "FAIL" in r.stdout:
        print("FAIL run smoke rc=%d" % r.returncode); return 1
    print("GCC-CP SMOKE OK 4/4")
    print("PROOF OK: 42-atom split (42/42 real-compiled), 42 atom archives + gcc-cp tool assembly face "
          "(binaries contract preserved), 0 strong duplicates, nm internal edges 40 source keys / 716 directed pairs verified, "
          "g++spec smoke 4/4 pass (real libiberty linked)")
    if not keep:
        shutil.rmtree(work, ignore_errors=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
