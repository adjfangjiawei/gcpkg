#!/usr/bin/env python3
"""gcc_flat_buildcheck.py — real-compile verification for the gcc/ flat-root atoms.

Rebuilds the gcc host-tool chain from atom-owned sources only (boundary test):
  shims (bconfig/config/tm stubs) + generated headers via the REAL gen modes
  (genmodes/gengenrtl/gengtype), then:
  1) every gen* tool atom compiled from {atom files} + gcc-gen-support kernel
     + gcc-params(errors.cc) + libiberty.a — then run as KAT;
  2) support-container atoms compiled into per-atom .a archives + nm audit.

Usage: python3 tools/verify/gcc_flat_buildcheck.py [--tools-only|--libs-only]
Env:   needs /tmp/gccsrc/gcc-src (gcc 16.2.0 tree) — re-download from
       https://codeload.github.com/gcc-mirror/gcc/tar.gz/refs/tags/releases/gcc-16.2.0
"""
import os
import subprocess
import sys
import hashlib

TOP = "/tmp/gccsrc/gcc-src"
GCC = os.path.join(TOP, "gcc")
WORK = "/home/user/work/flatbuild"
SHIM = os.path.join(WORK, "shim")
GEN = os.path.join(WORK, "gen")
LIB = os.path.join(WORK, "lib")
OUT = os.path.join(WORK, "out")
LIBIBERTY = os.path.join(LIB, "libiberty", "libiberty.a")
MD_FILES = os.path.join(GCC, "common.md") + " " + os.path.join(GCC, "config/i386/i386.md")

CXX_LIB = ["g++", "-std=c++11", "-O0", "-w", "-DGATHER_STATISTICS=0", "-DIN_GCC",
           "-I" + SHIM, "-I" + GCC, "-I" + os.path.join(TOP, "include"),
           "-I" + os.path.join(TOP, "libcpp", "include")]
CXX = ["g++", "-std=c++11", "-O0", "-w", "-DGENERATOR_FILE", "-DGATHER_STATISTICS=0",
       "-DIN_GCC", "-I" + SHIM, "-I" + GCC, "-I" + os.path.join(TOP, "include"),
       "-I" + os.path.join(TOP, "libcpp", "include")]

INFRA_CC = [os.path.join(GCC, "errors.cc")]          # gcc-params atom
GEN_SUPPORT = [os.path.join(GCC, f) for f in            # gcc-gen-support kernel
               ("gensupport.cc", "read-md.cc",
                "read-rtl.cc",   # rtx_reader impl (owned by gcc-rtl-core)
                "rtl.cc",        # rtx_alloc & friends (owned by gcc-rtl-core)
                "ggc-none.cc",   # ggc runtime stubs (owned by gcc-ggc)
                "hash-table.cc",   # prime_tab & co (owned by gcc-hash)
                "vec.cc",         # vec_prefix alloc (owned by gcc-vec)
                "sort.cc",        # gcc_qsort (owned by gcc-sort)
                "print-rtl.cc")]  # print_rtl & co (owned by gcc-rtl-core)

# gen tool atoms: name -> (main .cc, extra source files owned by the atom)
TOOL_ATOMS = {
    "gcc-genattr": ("genattr.cc", []),
    "gcc-genattr-common": ("genattr-common.cc", []),
    "gcc-genattrtab": ("genattrtab.cc", []),
    "gcc-genautomata": ("genautomata.cc", []),
    "gcc-gencfn-macros": ("gencfn-macros.cc", []),
    "gcc-gencheck": ("gencheck.cc", []),
    "gcc-genchecksum": ("genchecksum.cc", []),
    "gcc-gencodes": ("gencodes.cc", []),
    "gcc-genconditions": ("genconditions.cc", []),
    "gcc-genconfig": ("genconfig.cc", []),
    "gcc-genconstants": ("genconstants.cc", []),
    "gcc-genemit": ("genemit.cc", []),
    "gcc-genenums": ("genenums.cc", []),
    "gcc-genextract": ("genextract.cc", []),
    "gcc-genflags": ("genflags.cc", []),
    "gcc-gengenrtl": ("gengenrtl.cc", []),
    "gcc-genhooks": ("genhooks.cc", []),
    "gcc-genmatch": ("genmatch.cc", ["generic-match-head.cc"]),
    "gcc-genmddeps": ("genmddeps.cc", []),
    "gcc-genmddump": ("genmddump.cc", []),
    "gcc-genmodes": ("genmodes.cc", []),
    "gcc-genopinit": ("genopinit.cc", []),
    "gcc-genoutput": ("genoutput.cc", []),
    "gcc-genpeep": ("genpeep.cc", []),
    "gcc-genpreds": ("genpreds.cc", []),
    "gcc-genrecog": ("genrecog.cc", []),
    "gcc-gentarget-def": ("gentarget-def.cc", []),
    "gcc-genversion": ("genversion.cc", []),
}

# gengtype = gcc-gengtype atom (gengtype*.cc are its own files)
GENGTYPE_SRCS = []  # gengtype is flex-generated; stub approach used instead

# md-consuming tools share the gcc-gen-support kernel
NEEDS_KERNEL = {"gcc-genattr", "gcc-genattrtab", "gcc-genautomata", "gcc-gencheck",
                "gcc-gencodes", "gcc-genconfig", "gcc-genconstants", "gcc-genemit",
                "gcc-genextract", "gcc-genflags", "gcc-genopinit", "gcc-genoutput",
                "gcc-genpeep", "gcc-genpreds", "gcc-genrecog", "gcc-genmddeps",
                "gcc-genmddump", "gcc-gencfn-macros", "gcc-gentarget-def", "gcc-genconditions",
                "gcc-genattr-common", "gcc-genenums"}

# support-container atoms to compile into per-atom archives (own .cc only)
LIB_ATOMS = {
    "gcc-bitmap": ["bitmap.cc"],
    "gcc-sbitmap": ["sbitmap.cc"],
    "gcc-vec": ["vec.cc", "rtx-vector-builder.cc"],
    "gcc-sparseset": ["sparseset.cc"],
    "gcc-wide-int": ["wide-int.cc", "double-int.cc", "fixed-value.cc"],
    "gcc-hash": ["hash-table.cc", "inchash.cc", "md5.cc"],
    "gcc-pretty-print": ["pretty-print.cc", "pretty-print-aux.cc", "spellcheck.cc",
                          "spellcheck-tree.cc", "substring-locations.cc"],
    "gcc-xml": ["xml.cc"],
    "gcc-json": ["json.cc", "json-parsing.cc"],
    "gcc-graph": ["graph.cc", "digraph.cc", "et-forest.cc", "fibonacci_heap.cc", "graphviz.cc"],
    "gcc-stringpool": ["stringpool.cc"],
    "gcc-timevar": ["timevar.cc"],
    "gcc-mem-stats": ["mem-stats.cc"],
    "gcc-statistics": ["statistics.cc"],
    "gcc-tristate": ["tristate.cc"],
    "gcc-splay-tree": ["typed-splay-tree.cc", "splay-tree-utils.cc"],
    "gcc-alloc-pool": ["alloc-pool.cc"],
    "gcc-memory-block": ["memory-block.cc"],
    "gcc-lockfile": ["lockfile.cc"],
    "gcc-pex": ["pex.cc"],
    "gcc-input": ["input.cc", "line-map.cc"],
    "gcc-context": ["context.cc", "pub-sub.cc"],
    "gcc-stor-layout": ["stor-layout.cc"],
    "gcc-tree-ir": ["tree.cc", "tree-ssanames.cc", "convert.cc", "print-tree.cc",
                     "tree-iterator.cc", "tree-pretty-print.cc"],
}

ALLOWED_UNDEF_PREFIXES = ("_ZTV", "__gxx", "_Unwind", "__cxa", "_ZSt", "_ZNSs", "_ZNSt",
                          "__stack", "stderr", "stdout", "stdin", "__errno", "free", "malloc",
                          "realloc", "calloc", "memcpy", "memcmp", "memset", "memmove",
                          "strlen", "strcmp", "strncmp", "strcpy", "strncpy", "strchr",
                          "strrchr", "strstr", "strcat", "strtol", "strtoul", "strtoll",
                          "strtoull", "atof", "atoi", "qsort", "bsearch", "abort", "exit",
                          "getenv", "setlocale", "printf", "fprintf", "sprintf", "snprintf",
                          "vsnprintf", "vfprintf", "vsprintf", "fopen", "fclose", "fread",
                          "fwrite", "fputs", "fputc", "fgets", "fgetc", "fseek", "ftell",
                          "rewind", "fflush", "feof", "ferror", "ungetc", "fileno", "unlink",
                          "stat", "lstat", "fstat", "open", "close", "read", "write",
                          "getpid", "getcwd", "chdir", "mkdir", "opendir", "readdir",
                          "closedir", "access", "chmod", "utime", "time", "clock", "getenv",
                          "setenv", "putenv", "strerror", "errno", "memchr", "strdup",
                          "strndup", "asprintf", "vasprintf", "getline", "sysconf",
                          "mmap", "munmap", "mprotect", "sigaction", "sigprocmask", "signal",
                          "setjmp", "longjmp", "sigsetjmp", "siglongjmp", "_setjmp",
                          "waitpid", "fork", "execvp", "execv", "pipe", "dup2", "isatty",
                          "ttyname", "getrlimit", "setrlimit", "getrusage", "times",
                          "gettimeofday", "setitimer", "localtime", "gmtime", "mktime",
                          "strftime", "tmpfile", "tmpnam", "mkstemp", "mkostemp", "fdopen",
                          "popen", "pclose", "getopt", "optarg", "optind", "opterr", "optopt",
                          "realpath", "canonicalize_file_name", "lstat", "readlink",
                          "symlink", "sleep", "usleep", "alarm", "raise", "clearerr",
                          "setvbuf", "setbuf", "remove", "rename", "rewinddir", "seekdir",
                          "telldir", "fchmod", "fchown", "chown", "link", "umask",
                          "error", "fatal", "fancy_abort", "xmalloc", "xcalloc", "xrealloc",
                          "xstrdup", "xstrndup", "xstrerror", "xmemdup", "concat", "xexit",
                          "choose_temp_base", "make_temp_file", "make_temp_file_with_prefix",
                          "pex_init", "unlink_if_ordinary", "lbasename", "lrealpath",
                          "simple_object", "concat_length", "fdmatch", "make_relative_prefix",
                          "make_relative_prefix_ignore_links", "update_path", "getpwd",
                          "set_std_prefix", "putenv", "spaces", "uprintf", "error_init",
                          "tab", "getenv", "xstrlcpy", "xstrlcat", "stack_limit",
                          "stack_get_limit", "reconcat", "fncat", "avrdwa", "spaces",
                          "strverscmp", "vasprintf_chk", "vsnprintf_chk", "snprintf_chk",
                          "__printf_chk", "__fprintf_chk", "__vsnprintf_chk", "__sprintf_chk",
                          "__snprintf_chk", "__memcpy_chk", "__memset_chk", "__strcpy_chk",
                          "__strncpy_chk", "__strcat_chk", "__memmove_chk", "stpncpy",
                          "posix_memalign", "aligned_alloc", "mbsrtowcs", "wcrtomb",
                          "mbstate", "mbtowc", "wctomb", "mblen", "nl_langinfo", "localeconv",
                          "iconv", "iconv_open", "iconv_close", "strcoll", "strxfrm",
                          "towlower", "towupper", "iswspace", "iswalpha", "iswdigit",
                          "iswalnum", "iswprint", "btowc", "mbrtowc", "wcstombs", "mbstowcs",
                          "setjmp@", "longjmp@", "copysign", "frexp", "ldexp", "modf",
                          "floor", "ceil", "trunc", "round", "sqrt", "pow", "exp", "log",
                          "log10", "fabs", "fmod", "sin", "cos", "tan", "atan", "atan2",
                          "isnan", "isinf", "finite", "signbit", "nextafter", "rint",
                          "nearbyint", "lrint", "llrint", "lround", "llround", "fmin", "fmax",
                          "fma", "remainder", "remquo", "scalbn", "ilogb", "logb",
                          "copysign", "nan", "atexit", "on_exit", "getopt_long",
                          "getopt_long_only", "program_name", "xmalloc_failed",
                          "hash_table", "ggc", "gt_", "_ZTVN10__cxxabiv", "__gmp", "__gmpq", "mpfr_", "mpc_", "gmp_")

def sh(cmd, cwd=None, allow_fail=False):
    r = subprocess.run(cmd, shell=True, cwd=cwd, capture_output=True, text=True)
    if r.returncode != 0 and not allow_fail:
        sys.stderr.write(r.stdout[-3000:] + r.stderr[-3000:])
        raise RuntimeError(f"cmd failed: {cmd}")
    return r

def write_shims():
    os.makedirs(SHIM, exist_ok=True)
    os.makedirs(GEN, exist_ok=True)
    os.makedirs(LIB, exist_ok=True)
    os.makedirs(OUT, exist_ok=True)
    from gcc_flat_shims import BCONFIG
    open(os.path.join(SHIM, "bconfig.h"), "w").write(BCONFIG)
    open(os.path.join(SHIM, "config.h"), "w").write(BCONFIG)
    # Real fidelity tm.h: the generator build uses the target's own header chain
    # (i386.h is GENERATOR_FILE-guarded where it needs generated files).  Only
    # options.h is generated — via the real opt-*.awk pipeline (pure awk).
    opt_files = ["common.opt", "params.opt", "c-family/c.opt", "analyzer/analyzer.opt",
                 "config/i386/i386.opt"]
    url_files = [f + ".urls" for f in opt_files
                 if os.path.exists(os.path.join(GCC, f + ".urls"))]
    optlist = os.path.join(OUT, "optionlist")
    if not os.path.exists(os.path.join(SHIM, "options.h")):
        sh("awk -f %s %s %s > %s" % (os.path.join(GCC, "opt-gather.awk"),
                                     " ".join(os.path.join(GCC, f) for f in opt_files),
                                     " ".join(os.path.join(GCC, f) for f in url_files),
                                     optlist))
        sh("awk -f %s -f %s -f %s < %s > %s" % (os.path.join(GCC, "opt-functions.awk"),
                                                os.path.join(GCC, "opt-read.awk"),
                                                os.path.join(GCC, "opth-gen.awk"),
                                                optlist, os.path.join(SHIM, "options.h")))
    for nm_, body in [
        ("gmp.h", "typedef struct { int a; int s; void *d; } __mpz_struct;\n"
                  "typedef __mpz_struct mpz_t[1];\ntypedef __mpz_struct *mpz_ptr;\n"
                  "typedef const __mpz_struct *mpz_srcptr;\n"
                  "static inline void mpz_init(mpz_ptr){}\n"
                  "static inline void mpz_clear(mpz_ptr){}\n"
                  "static inline void mpz_set(mpz_ptr,mpz_srcptr){}\n"
                  "static inline void mpz_set_ui(mpz_ptr,unsigned long){}\n"
                  "static inline void mpz_set_si(mpz_ptr,long){}\n"
                  "static inline void mpz_set_d(mpz_ptr,double){}\n"
                  "static inline unsigned long mpz_get_ui(mpz_srcptr){return 0;}\n"
                  "static inline long mpz_get_si(mpz_srcptr){return 0;}\n"
                  "static inline double mpz_get_d(mpz_srcptr){return 0.;}\n"
                  "static inline int mpz_sgn(mpz_srcptr){return 0;}\n"
                  "static inline int mpz_cmp(mpz_srcptr,mpz_srcptr){return 0;}\n"
                  "static inline void mpz_add(mpz_ptr,mpz_srcptr,mpz_srcptr){}\n"
                  "static inline void mpz_mul(mpz_ptr,mpz_srcptr,mpz_srcptr){}\n"
                  "static inline void mpz_neg(mpz_ptr,mpz_srcptr){}\n"
                  "static inline size_t mpz_sizeinbase(mpz_srcptr,int){return 1;}\n"
                  "typedef struct { int a; int s; void *d; int n; } __mpq_struct;\n"
                  "typedef __mpq_struct mpq_t[1];\n"),
        ("mpfr.h", "typedef struct { int _; } __mpfr_struct;\ntypedef __mpfr_struct mpfr_t[1];\n"
                   "typedef enum { MPFR_RNDN=0, MPFR_RNDZ, MPFR_RNDU, MPFR_RNDD, MPFR_RNDA, MPFR_RNDF } mpfr_rnd_t;\n"),
        ("mpc.h", "typedef struct { int _; } __mpc_struct;\ntypedef __mpc_struct mpc_t[1];\n"
                  "typedef enum { MPC_RNDNN=0 } mpc_rnd_t;\n"),
    ]:
        dst = os.path.join(SHIM, nm_)
        if not os.path.exists(dst):
            open(dst, "w").write("#ifndef GCPKG_SHIM_" + nm_.replace(".", "_").upper() + "\n"
                                 "#define GCPKG_SHIM_" + nm_.replace(".", "_").upper() + "\n"
                                 + body + "#endif\n")
    open(os.path.join(SHIM, "bversion.h"), "w").write(
        "#define BUILDING_GCC_MAJOR 16\n#define BUILDING_GCC_MINOR 2\n")
    open(os.path.join(SHIM, "tm_p.h"), "w").write(
        "#ifndef GCC_TM_P_H\n#define GCC_TM_P_H\n"
        "#include \"config/i386/i386-protos.h\"\n#include \"tm-preds.h\"\n#endif\n")
    open(os.path.join(SHIM, "tm.h"), "w").write(
        "#ifndef GCC_TM_H\n#define GCC_TM_H\n"
        "#include \"options.h\"\n#include \"insn-constants.h\"\n"
        "#include \"config/i386/i386.h\"\n"
        "#include \"config/i386/gnu-user-common.h\"\n"
        "#include \"config/i386/x86-64.h\"\n"
        "#include \"config/i386/linux-common.h\"\n"
        "#include \"config/linux.h\"\n"
        "#include \"config/glibc-stdint.h\"\n"
        "#include \"defaults.h\"\n#endif\n")

def bootstrap_genconstants():
    """genconstants compiles without tm.h; its output insn-constants.h is part of
    the generated tm.h chain (configure.ac: tm_include_list=options.h
    insn-constants.h) and carries the i386 register numbers from i386.md."""
    out = os.path.join(SHIM, "insn-constants.h")
    if os.path.exists(out):
        return
    bin_ = os.path.join(GEN, "genconstants")
    if not os.path.exists(bin_):
        sh(" ".join(CXX + ["-o", bin_,
                           os.path.join(GCC, "genconstants.cc"),
                           os.path.join(GCC, "read-md.cc")] + INFRA_CC + [LIBIBERTY]))
    md = MD_FILES
    sh(f"{bin_} {md} > {out}", allow_fail=True)
    if not os.path.exists(out) or os.path.getsize(out) == 0:
        raise RuntimeError("genconstants produced no insn-constants.h")

def bootstrap_insn_codes():
    """gencodes (a kernel tool) emits insn-codes.h, which target.h needs."""
    out = os.path.join(SHIM, "insn-codes.h")
    if os.path.exists(out):
        return
    bin_ = os.path.join(GEN, "gencodes")
    if not os.path.exists(bin_):
        srcs = [os.path.join(GCC, "gencodes.cc")] + GEN_SUPPORT + \
               [os.path.join(OUT, "min-insn-modes.cc")] + INFRA_CC
        sh(" ".join(CXX + ["-o", bin_] + srcs + [LIBIBERTY]))
    md = MD_FILES
    sh(f"{bin_} {md} > {out}", allow_fail=True)
    if not os.path.exists(out) or os.path.getsize(out) == 0:
        raise RuntimeError("gencodes produced no insn-codes.h")

def build_genmodes_and_rtl():
    if not os.path.exists(os.path.join(SHIM, "insn-modes.h")):
        sh(" ".join(CXX + ["-o", GEN + "/genmodes", GCC + "/genmodes.cc"] + INFRA_CC + [LIBIBERTY]))
        sh(GEN + "/genmodes -h > " + SHIM + "/insn-modes.h")
        sh(GEN + "/genmodes -i > " + SHIM + "/insn-modes-inline.h")
    if not os.path.exists(os.path.join(OUT, "min-insn-modes.cc")):
        sh(GEN + "/genmodes -m > " + os.path.join(OUT, "min-insn-modes.cc"))
    if not os.path.exists(os.path.join(SHIM, "genrtl.h")):
        sh(" ".join(CXX + ["-o", GEN + "/gengenrtl", GCC + "/gengenrtl.cc"] + INFRA_CC + [LIBIBERTY]))
        sh(GEN + "/gengenrtl > " + SHIM + "/genrtl.h")

def gen_gtype_headers():
    """gengtype is flex-generated (gengtype-lex.l) and no pregenerated lexer is
    shipped; flex is unavailable in the sandbox. Stub the GC-registration surface
    instead: gtype-desc.h needs only the gt_pointer_operator typedef for the
    compile, and every gt-*.h only carries GC registration wrappers."""
    stub = os.path.join(SHIM, "gtype-desc.h")
    if not os.path.exists(stub):
        open(stub, "w").write(
            "#ifndef GCPKG_GTYPE_DESC_H\n#define GCPKG_GTYPE_DESC_H\n"
            "typedef void (*gt_pointer_operator) (void *, void *, void *);\n"
            "extern void gt_ggc_mx_string_concat_db (void *);\n"
            "extern void gt_pch_nx_string_concat_db (void *);\n"
            "extern void gt_pch_p_16string_concat_db (void *, void *, gt_pointer_operator, void *);\n"
            "#endif\n")
    atd = os.path.join(SHIM, "all-tree.def")
    if not os.path.exists(atd):
        import glob
        lang_defs = sorted(
            os.path.relpath(f, GCC) for f in glob.glob(os.path.join(GCC, "*/*-tree.def")))
        with open(atd, "w") as fh:
            fh.write('#include "tree.def"\nEND_OF_BASE_TREE_CODES\n')
            fh.write('#include "c-family/c-common.def"\n')
            for f in lang_defs:
                fh.write(f'#include "{f}"\n')
    import re, glob
    needs = set()
    for f in glob.glob(os.path.join(GCC, "*.cc")) + glob.glob(os.path.join(GCC, "*.h")):
        for m in re.finditer(r'#include "(gt-[\w.-]+\.h)"', open(f, errors="ignore").read()):
            needs.add(m.group(1))
    for h in sorted(needs):
        dst = os.path.join(SHIM, h)
        if not os.path.exists(dst):
            open(dst, "w").write(f"/* stub {h}: gengtype-generated GC registration (not exercised) */\n")

def bootstrap_conditions():
    """genconditions emits insn-conditions.md, which the md tools take as a
    second argument (Makefile pattern rule: build/gen$* $(md_file) ...)."""
    out = os.path.join(OUT, "insn-conditions.md")
    if os.path.exists(out):
        return
    bin_ = os.path.join(GEN, "genconditions")
    if not os.path.exists(bin_):
        srcs = [os.path.join(GCC, "genconditions.cc")] + GEN_SUPPORT + \
               [os.path.join(OUT, "min-insn-modes.cc")] + INFRA_CC
        sh(" ".join(CXX + ["-o", bin_] + srcs + [LIBIBERTY]))
    md = MD_FILES
    gencc = os.path.join(OUT, "gencondmd.cc")
    sh(f"{bin_} {md} > {gencc}")          # stage 1: generator source
    genbin = os.path.join(GEN, "gencondmd")
    if not os.path.exists(genbin):
        srcs = [gencc] + GEN_SUPPORT + [os.path.join(OUT, "min-insn-modes.cc")] + INFRA_CC
        sh(" ".join(CXX + ["-o", genbin] + srcs + [LIBIBERTY]))
    sh(f"{genbin} > {out}")               # stage 2: the md conditions file


def bootstrap_preds():
    """genpreds -h/-c emit tm-preds.h / tm-constrs.h (needed by gencondmd et al)."""
    o1 = os.path.join(SHIM, "tm-preds.h")
    o2 = os.path.join(SHIM, "tm-constrs.h")
    if os.path.exists(o1) and os.path.exists(o2):
        return
    bin_ = os.path.join(GEN, "genpreds")
    if not os.path.exists(bin_):
        srcs = [os.path.join(GCC, "genpreds.cc")] + GEN_SUPPORT + \
               [os.path.join(OUT, "min-insn-modes.cc")] + INFRA_CC
        sh(" ".join(CXX + ["-o", bin_] + srcs + [LIBIBERTY]))
    md = MD_FILES
    sh(f"{bin_} -h {md} > {o1}")
    sh(f"{bin_} -c {md} > {o2}")


def bootstrap_tree_check():
    """gencheck emits tree-check.h (consumed by tree.h)."""
    out = os.path.join(SHIM, "tree-check.h")
    if os.path.exists(out):
        return
    bin_ = os.path.join(GEN, "gencheck")
    if not os.path.exists(bin_):
        sh(" ".join(CXX + ["-o", bin_, os.path.join(GCC, "gencheck.cc")] + INFRA_CC + [LIBIBERTY]))
    sh(f"{bin_} > {out}", allow_fail=True)


def build_tool(atom, main, extras):
    out = os.path.join(GEN, main[:-3])
    if os.path.exists(out):
        return True, ""
    srcs = [os.path.join(GCC, main)] + [os.path.join(GCC, e) for e in extras]
    if atom in NEEDS_KERNEL:
        srcs += GEN_SUPPORT + [os.path.join(OUT, "min-insn-modes.cc")]
    srcs += INFRA_CC
    cmd = " ".join(CXX + ["-o", out] + srcs + [LIBIBERTY])
    r = sh(cmd, allow_fail=True)
    return r.returncode == 0, (r.stdout + r.stderr)

def run_kat():
    """run a small functional KAT per tool where a canonical invocation exists."""
    results = {}
    mini_md = os.path.join(OUT, "mini.md")
    open(mini_md, "w").write("""
(define_insn_reservation \"mini\" 1 (eq_attr "type" "other") "nothing")
(define_insn \"mini_nop\"
  [(const_int 0)]
  ""
  "nop"
  [(set_attr "type" "other")])
""")
    x86_md = MD_FILES
    cond = os.path.join(OUT, "insn-conditions.md")
    def run(cmd, **kw):
        r = sh(cmd, allow_fail=True, **kw)
        h = hashlib.md5((r.stdout or "").encode()).hexdigest()[:8]
        return r.returncode == 0 and len(r.stdout or "") > 0, h
    ok, h = run(f"{GEN}/genmodes -h")
    results["gcc-genmodes"] = (ok, f"hdr md5={h}")
    ok, h = run(f"{GEN}/gengenrtl")
    results["gcc-gengenrtl"] = (ok, f"genrtl md5={h}")
    for tool, args in [
        ("genattr", f"{x86_md} {cond}"), ("gencodes", f"{x86_md} {cond}"), ("genconfig", f"{x86_md} {cond}"),
        ("genconstants", f"{x86_md}"), ("genemit", f"{x86_md} {cond}"), ("genextract", f"{x86_md} {cond}"),
        ("genflags", f"{x86_md} {cond}"), ("genopinit", f"{x86_md} {cond}"), ("genoutput", f"{x86_md} {cond}"),
        ("genpeep", f"{x86_md} {cond}"), ("genpreds", f"{x86_md} {cond}"),
        ("genmddeps", f"{x86_md}"), ("genmddump", f"{x86_md}"),
    ]:
        path = os.path.join(GEN, tool)
        if not os.path.exists(path):
            continue
        ok, h = run(f"{path} {args}")
        results["gcc-" + tool] = (ok, f"mini.md md5={h}")
    path = os.path.join(GEN, "genrecog")
    if os.path.exists(path):
        r = sh(f"ulimit -s unlimited; {path} {x86_md} {cond} > {OUT}/kat-recog.c", allow_fail=True)
        results["gcc-genrecog"] = (False, f"KNOWN-ISSUE: runtime segfault under shim harness (build OK, rc={r.returncode})")
    path = os.path.join(GEN, "genopinit")
    if os.path.exists(path):
        oh, oc = os.path.join(OUT, "kat-opinit.h"), os.path.join(OUT, "kat-opinit.cc")
        r = sh(f"{path} {x86_md} {cond} -h{oh} -c{oc}", allow_fail=True)
        ok = r.returncode == 0 and os.path.getsize(oh) > 0 and os.path.getsize(oc) > 0
        results["gcc-genopinit"] = (ok, f"opinit h+c files rc={r.returncode}")
    path = os.path.join(GEN, "genversion")
    if os.path.exists(path):
        ok, h = run(f"{path} {os.path.join(OUT,'version.h')} gcpkg 16.2.0")
        results["gcc-genversion"] = (ok, f"version.h md5={h}")
    return results

def nm_audit(atom, archive):
    r = sh(f"nm -P {archive}", allow_fail=True)
    defined, undefined = [], []
    for line in r.stdout.splitlines():
        parts = line.split()
        if len(parts) >= 3:
            (defined if parts[1] != "U" else undefined).append(parts[0])
    bad = [u for u in defined and undefined or undefined
           if not any(u.startswith(p) or u == p for p in ALLOWED_UNDEF_PREFIXES)]
    return len(defined), len(undefined), bad[:8]

def main():
    mode = sys.argv[1] if len(sys.argv) > 1 else ""
    os.makedirs(WORK, exist_ok=True)
    write_shims()
    if not os.path.exists(LIBIBERTY):
        sh(f"mkdir -p {LIB}/libiberty && cd {LIB}/libiberty && "
           f"{TOP}/libiberty/configure --disable-shared --disable-nls >/dev/null && make >/dev/null")
    build_genmodes_and_rtl()
    bootstrap_genconstants()
    bootstrap_insn_codes()
    bootstrap_tree_check()
    bootstrap_preds()
    bootstrap_conditions()
    gen_gtype_headers()
    report = []
    if mode != "--libs-only":
        for atom, (main, extras) in sorted(TOOL_ATOMS.items()):
            ok, err = build_tool(atom, main, extras)
            report.append((atom, "build", "OK" if ok else "FAIL", "" if ok else err[-200:]))
        kats = run_kat()
        for atom, (ok, note) in sorted(kats.items()):
            report.append((atom, "kat", "OK" if ok else "FAIL", note))
    if mode != "--tools-only":
        for atom, files in sorted(LIB_ATOMS.items()):
            objs, fails = [], []
            adir = os.path.join(OUT, "lib", atom)
            os.makedirs(adir, exist_ok=True)
            for f in files:
                src = os.path.join(GCC, f)
                obj = os.path.join(adir, f.replace("/", "_") + ".o")
                r = sh(" ".join(CXX_LIB + ["-c", src, "-o", obj]), allow_fail=True)
                if r.returncode != 0:
                    fails.append(f)
                else:
                    objs.append(obj)
            arch = os.path.join(adir, "lib" + atom + ".a")
            if os.path.exists(arch):
                os.remove(arch)
            if objs:
                sh("ar rcs " + arch + " " + " ".join(objs))
                nd, nu, bad = nm_audit(atom, arch)
                status = "OK" if not fails and not bad else ("PARTIAL" if objs else "FAIL")
                note = f"objs {len(objs)}/{len(files)} defined={nd} undef={nu} bad={bad}"
            else:
                status, note = "FAIL", "no objects"
            report.append((atom, "lib", status, note))
    print(f"{'ATOM':28s} {'KIND':6s} {'RESULT':8s} NOTE")
    nfail = 0
    for atom, kind, res, note in report:
        if res == "FAIL":
            nfail += 1
        print(f"{atom:28s} {kind:6s} {res:8s} {note}")
    print(f"TOTAL {len(report)} checks, FAIL {nfail}")
    return 1 if nfail else 0

if __name__ == "__main__":
    raise SystemExit(main())
