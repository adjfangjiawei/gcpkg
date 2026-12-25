#!/usr/bin/env python3
"""llvm direct-compile proof (gcpkg llvm 役一) — demangle + support 双库真编实证.

Usage: python3 tools/verify/llvm_direct_proof.py <llvm-project-src-root> <work>

宿主无 cmake/ninja/clang——按仓内 gcc--gnu shim 直编判例,用 g++ 12.2 -std=c++17
直编 LLVM 23.1.7 库（打破"需配套 clang 构建链"判语）：
  1. 生成 llvm/Config/{config.h,llvm-config.h,abi-breaking.h}（Linux x86_64 真值,
     上游 *.cmake 模板逐条展开; #define X 0 一律改 /* #undef X */ 形——避 #ifdef 语义坑）
  2. llvm/lib/Demangle 全量 .cpp 直编 -> libLLVMDemangle.a -> 四家 demangle 冒烟 7/7
     （itanium/noparams/rust/dlang/dlang-main/msvc——断言取自 llvm unittests 真例）
  3. llvm/lib/Support 全量 .cpp（g++）+ reg*.c 五件（gcc -std=c11）直编 ->
     libLLVMSupport.a -> APInt/StringRef/SmallVector/path/VersionTuple/raw_ostream 冒烟 10/10
     （-I 含 libc/shared（APFloat 的 shared/math.h）+ third-party/siphash/include（SipHash.cpp））
  4. nm 对账（定义符号数>0）+ 链双库（support 依赖 demangle——真构建同形）

依赖: llvm-project 23.1.7 源码树（codeload 镜像:
  https://codeload.github.com/llvm/llvm-project/tar.gz/refs/tags/llvmorg-23.1.7
  sha256=c1ae583704cd0dbe66cc4face8b5ce4c1a0e2424cc019812cea5c2fb739ccea2）
"""
import os, shutil, subprocess, sys

CONFIG_H = r"""/* Generated for llvm direct-compile proof (gcpkg llvm役) — from config.h.cmake, Linux x86_64 truth values */
#ifndef GCPKG_LLVM_CONFIG_H
#define GCPKG_LLVM_CONFIG_H
#include "llvm/Config/llvm-config.h"
#define BUG_REPORT_URL "https://github.com/llvm/llvm-project/issues/"
#define PACKAGE_NAME "LLVM"
#define PACKAGE_VERSION "23.1.7"
#define PACKAGE_VENDOR "LLVM (http://llvm.org/):"
#define ENABLE_BACKTRACES 1
#define ENABLE_CRASH_OVERRIDES 1
#define LLVM_ENABLE_CRASH_DUMPS 1
#define LLVM_WINDOWS_PREFER_FORWARD_SLASH 0
#define HAVE_BACKTRACE 1
#define BACKTRACE_HEADER <execinfo.h>
/* #undef HAVE_CRASHREPORTER_INFO */
/* #undef HAVE_DECL_ARC4RANDOM */
#define HAVE_DECL_FE_ALL_EXCEPT 1
#define HAVE_DECL_FE_INEXACT 1
/* #undef HAVE_DECL_STRERROR_S */
#define HAVE_DLOPEN 1
/* #undef HAVE_FFI_CALL */
#define HAVE_FUTIMENS 1
#define HAVE_FUTIMES 1
#define HAVE_GETPAGESIZE 1
#define HAVE_GETRUSAGE 1
#define HAVE_ISATTY 1
/* #undef HAVE_LIBEDIT */
/* #undef HAVE_LIBPFM */
/* #undef HAVE_LIBPSAPI */
#define HAVE_LIBPTHREAD 1
#define HAVE_PTHREAD_GETNAME_NP 1
#define HAVE_PTHREAD_SETNAME_NP 1
/* #undef HAVE_PTHREAD_GET_NAME_NP */
/* #undef HAVE_PTHREAD_SET_NAME_NP */
/* #undef HAVE_MACH_MACH_H */
#define HAVE_MALLINFO 1
#define HAVE_MALLINFO2 1
/* #undef HAVE_MALLOC_MALLOC_H */
/* #undef HAVE_MALLOC_ZONE_STATISTICS */
#define HAVE_POSIX_SPAWN 1
#define HAVE_PREAD 1
#define HAVE_PTHREAD_H 1
#define HAVE_PTHREAD_MUTEX_LOCK 1
#define HAVE_PTHREAD_RWLOCK_INIT 1
#define HAVE_SBRK 1
#define HAVE_SETENV 1
#define HAVE_SIGALTSTACK 1
#define HAVE_STRERROR_R 1
#define HAVE_SYSCONF 1
#define HAVE_SYS_MMAN_H 1
#define HAVE_SYS_IOCTL_H 1
#define HAVE_SYSEXITS_H 1
/* #undef HAVE_STRUCT_STAT_ST_MTIMESPEC_TV_NSEC */
#define HAVE_STRUCT_STAT_ST_MTIM_TV_NSEC 1
#define HAVE_UNISTD_H 1
/* #undef HAVE_VALGRIND_VALGRIND_H */
#define HAVE__ALLOCA 1
#define HAVE__UNWIND_BACKTRACE 1
#define HAVE___ALLOCA 1
/* #undef HAVE___ASHLDI3 */
/* #undef HAVE___ASHRDI3 */
/* #undef HAVE___CHKSTK */
/* #undef HAVE___CMPDI2 */
/* #undef HAVE___DIVDI3 */
/* #undef HAVE___FIXDFDI */
/* #undef HAVE___FIXSFDI */
/* #undef HAVE___FLOATDIDF */
/* #undef HAVE___LSHRDI3 */
/* #undef HAVE_BUILTIN_THREAD_POINTER */
#define HAVE_ICONV_H 1
/* #undef HAVE_ZLIB_H */
/* #undef HAVE_ZSTD_H */
/* feature macros */
/* #undef LLVM_ENABLE_CURL */
/* #undef LLVM_ENABLE_HTTPLIB */
/* #undef LLVM_ENABLE_ZLIB */
/* #undef LLVM_ENABLE_ZSTD */
/* #undef LLVM_ENABLE_DIA_SDK */
/* #undef HAVE_ICU */
#define HAVE_ICONV 1
/* #undef LLVM_USE_INTEL_JITEVENTS */
/* #undef LLVM_ENABLE_BLAKE3 */
/* #undef LLVM_ENABLE_SYSTEM_XXHASH */
/* #undef HAVE_FFI_H */
/* #undef HAVE_FFI_FFI_H */
/* #undef HAVE_FFI_CALL */
/* #undef HAVE_REGISTER_FRAME */
/* #undef HAVE_DEREGISTER_FRAME */
/* #undef HAVE_UNW_ADD_DYNAMIC_FDE */
/* #undef HAVE_MALLCTL */
/* #undef HAVE__CHSIZE_S */
/* #undef HAVE___CHKSTK_MS */
/* #undef LIBPFM_HAS_FIELD_CYCLES */
/* #undef HAVE_CRASHREPORTERCLIENT_H */
/* #undef HAVE_MACH_O_DYLD_H */
#endif
"""
LLVM_CONFIG_H = r"""/* Generated for llvm direct-compile proof (gcpkg llvm役) */
#ifndef GCPKG_LLVM_PUBLIC_CONFIG_H
#define GCPKG_LLVM_PUBLIC_CONFIG_H
/* #undef LLVM_ENABLE_CURL */
/* #undef LLVM_ENABLE_HTTPLIB */
#define LLVM_VERSION_MAJOR 23
#define LLVM_VERSION_MINOR 1
#define LLVM_VERSION_PATCH 7
#define LLVM_VERSION_STRING "23.1.7"
#define LLVM_ENABLE_ZLIB 0
#define LLVM_ENABLE_ZSTD 0
#define LLVM_ENABLE_THREADS 1
#define LLVM_ENABLE_LLVM_EXPORT_ANNOTATIONS 0
#define LLVM_ON_UNIX 1
#define LLVM_DEFAULT_TARGET_TRIPLE "x86_64-unknown-linux-gnu"
#define LLVM_HOST_TRIPLE "x86_64-unknown-linux-gnu"
#define LLVM_VERSION_PRINTER_SHOW_HOST_TARGET_INFO 1
#define HAVE_SYSEXITS_H 1
#endif
"""
ABI_BREAKING_H = r"""/* Generated for llvm direct-compile proof (gcpkg llvm役) — from abi-breaking.h.cmake */
#ifndef GCPKG_LLVM_ABI_BREAKING_H
#define GCPKG_LLVM_ABI_BREAKING_H
/* #undef LLVM_ENABLE_ABI_BREAKING_CHECKS */
/* #undef LLVM_ENABLE_REVERSE_ITERATION */
#endif
"""
SMOKE_DEMANGLE_CC = r"""#include <cstdio>
#include <cstdlib>
#include <cstring>
#include "llvm/Demangle/Demangle.h"
static int check(const char *tag, char *got, const char *want) {
    if (!got) { std::printf("FAIL %s: null\n", tag); return 1; }
    int ok = std::strcmp(got, want) == 0;
    std::printf("%s: %s %s\n", tag, got, ok ? "OK" : "MISMATCH");
    std::free(got);
    return ok ? 0 : 1;
}
int main() {
    int bad = 0;
    bad += check("itanium", llvm::itaniumDemangle("_Z3fooi"), "foo(int)");
    bad += check("itanium-noparams", llvm::itaniumDemangle("_Z3fooi", false), "foo");
    bad += check("itanium2", llvm::itaniumDemangle("_ZN3foo3barEv"), "foo::bar()");
    bad += check("rust", llvm::rustDemangle("_RNvCs1234_7mycrate3foo"), "mycrate::foo");
    bad += check("dlang", llvm::dlangDemangle("_D8demangle4testZ"), "demangle.test");
    bad += check("dlang-main", llvm::dlangDemangle("_Dmain"), "D main");
    bad += check("msvc", llvm::microsoftDemangle("?foo@@YAXH@Z", nullptr, nullptr), "void __cdecl foo(int)");
    if (bad) { std::printf("LLVM-DEMANGLE SMOKE FAIL %d\n", bad); return 1; }
    std::puts("LLVM-DEMANGLE SMOKE OK 7/7");
    return 0;
}
"""
SMOKE_SUPPORT_CC = r"""#include <cstdio>
#include <cstring>
#include <string>
#include "llvm/ADT/APInt.h"
#include "llvm/ADT/StringRef.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/ADT/SmallString.h"
#include "llvm/Support/Path.h"
#include "llvm/Support/raw_ostream.h"
#include "llvm/Support/MemoryBuffer.h"
#include "llvm/Support/VersionTuple.h"
using namespace llvm;
static int bad = 0;
#define CHECK(tag, cond) do { if (!(cond)) { std::printf("FAIL %s\n", tag); bad++; } else std::printf("%s OK\n", tag); } while (0)
int main() {
    // APInt 大数运算
    APInt a(128, 0xdeadbeef), b(128, 0x1000);
    APInt c = a + b;
    CHECK("apint-add", c == APInt(128, 0xdeadbeef + 0x1000));
    CHECK("apint-mul", (APInt(64, 0x1000000000000) * APInt(64, 3)) == APInt(64, 0x3000000000000));
    // StringRef
    StringRef s("hello-world");
    CHECK("strref-split", s.split('-').first == "hello" && s.split('-').second == "world");
    CHECK("strref-endswith", s.ends_with("-world"));
    // SmallVector
    SmallVector<int, 4> v;
    for (int i = 0; i < 100; i++) v.push_back(i * i);
    CHECK("smallvec", v.size() == 100 && v[10] == 100 && v[99] == 9801);
    // path 操作
    SmallString<128> p("/usr/local/lib/libLLVMSupport.a");
    CHECK("path-filename", sys::path::filename(p) == "libLLVMSupport.a");
    sys::path::replace_extension(p, ".so");
    CHECK("path-replace-ext", p == "/usr/local/lib/libLLVMSupport.so");
    // VersionTuple 解析
    VersionTuple vt;
    CHECK("version-parse", !vt.tryParse("23.1.7") && vt.getMajor() == 23 && vt.getMinor() == 1 && vt.getSubminor() == 7);
    VersionTuple vt2; CHECK("version-parse-bad", vt2.tryParse("not-a-version"));
    // raw_ostream 到串
    std::string out;
    raw_string_ostream os(out);
    os << "llvm-" << 23 << '.' << 1 << '.' << 7;
    CHECK("rawostream", out == "llvm-23.1.7");
    if (bad) { std::printf("LLVM-SUPPORT SMOKE FAIL %d\n", bad); return 1; }
    std::puts("LLVM-SUPPORT SMOKE OK 10/10");
    return 0;
}
"""

def sh(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, **kw)

def main():
    if len(sys.argv) < 3:
        print(__doc__); return 2
    src_root, work = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2])
    llvm = os.path.join(src_root, "llvm")
    if not os.path.isdir(os.path.join(llvm, "lib", "Demangle")):
        print("FAIL: not an llvm-project source root:", src_root); return 1
    shutil.rmtree(work, ignore_errors=True)
    objd = os.path.join(work, "obj"); objs = os.path.join(work, "obj_support")
    incd = os.path.join(work, "include", "llvm", "Config")
    libd = os.path.join(work, "lib")
    for d in (objd, objs, incd, libd): os.makedirs(d)
    open(os.path.join(incd, "config.h"), "w").write(CONFIG_H)
    open(os.path.join(incd, "llvm-config.h"), "w").write(LLVM_CONFIG_H)
    open(os.path.join(incd, "abi-breaking.h"), "w").write(ABI_BREAKING_H)
    INCS = ["-I" + os.path.join(work, "include"), "-I" + os.path.join(llvm, "include"),
            "-I" + os.path.join(src_root, "libc"),
            "-I" + os.path.join(src_root, "third-party", "siphash", "include")]
    CXX = ["g++", "-std=c++17", "-O1", "-fPIC", "-w", "-DNDEBUG"] + INCS
    CC = ["gcc", "-std=c11", "-O1", "-fPIC", "-w", "-DNDEBUG", "-D_GNU_SOURCE"] + INCS

    # 1. demangle
    n_ok = 0
    for f in sorted(os.listdir(os.path.join(llvm, "lib", "Demangle"))):
        if not f.endswith(".cpp"): continue
        r = sh(CXX + ["-c", os.path.join(llvm, "lib", "Demangle", f),
                      "-o", os.path.join(objd, f[:-4] + ".o")])
        if r.returncode != 0:
            print("FAIL compile demangle", f); print(r.stderr[-1500:]); return 1
        n_ok += 1
    r = sh(["ar", "rcs", os.path.join(libd, "libLLVMDemangle.a")] +
           [os.path.join(objd, f) for f in sorted(os.listdir(objd)) if f.endswith(".o")])
    if r.returncode != 0: print("FAIL ar demangle"); return 1
    r = sh(["nm", "--defined-only", os.path.join(libd, "libLLVMDemangle.a")])
    dem_syms = sum(1 for l in r.stdout.splitlines() if len(l.split()) >= 3 and l.split()[1] in "TWRDBVW")
    if dem_syms < 100: print("FAIL demangle symbol count", dem_syms); return 1

    # 2. support (cpp + reg*.c)
    sup_ok, sup_fail = 0, []
    for f in sorted(os.listdir(os.path.join(llvm, "lib", "Support"))):
        p = os.path.join(llvm, "lib", "Support", f)
        if f.endswith(".cpp"):
            r = sh(CXX + ["-c", p, "-o", os.path.join(objs, f[:-4] + ".o")])
            if r.returncode != 0: sup_fail.append((f, r.stderr[-800:])); continue
            sup_ok += 1
        elif f in ("regcomp.c", "regerror.c", "regexec.c", "regfree.c", "regstrlcpy.c"):
            r = sh(CC + ["-c", p, "-o", os.path.join(objs, f[:-2] + ".o")])
            if r.returncode != 0: sup_fail.append((f, r.stderr[-800:])); continue
            sup_ok += 1
    if sup_fail:
        for f, e in sup_fail[:3]: print("FAIL compile support", f); print(e)
        return 1
    r = sh(["ar", "rcs", os.path.join(libd, "libLLVMSupport.a")] +
           [os.path.join(objs, f) for f in sorted(os.listdir(objs)) if f.endswith(".o")])
    if r.returncode != 0: print("FAIL ar support"); return 1
    r = sh(["nm", "--defined-only", os.path.join(libd, "libLLVMSupport.a")])
    sup_syms = sum(1 for l in r.stdout.splitlines() if len(l.split()) >= 3 and l.split()[1] in "TWRDBVW")
    if sup_syms < 1000: print("FAIL support symbol count", sup_syms); return 1

    # 3. smokes
    ddir = os.path.join(work, "smoke"); os.makedirs(ddir)
    open(os.path.join(ddir, "smoke_demangle.cc"), "w").write(SMOKE_DEMANGLE_CC)
    open(os.path.join(ddir, "smoke_support.cc"), "w").write(SMOKE_SUPPORT_CC)
    r = sh(["g++", "-std=c++17", "-O1"] + INCS +
           [os.path.join(ddir, "smoke_demangle.cc"), os.path.join(libd, "libLLVMDemangle.a"),
            "-o", os.path.join(ddir, "smoke_demangle")])
    if r.returncode != 0: print("FAIL link smoke_demangle"); print(r.stderr[-1500:]); return 1
    r = sh([os.path.join(ddir, "smoke_demangle")])
    print(r.stdout, end="")
    if r.returncode != 0 or "SMOKE OK 7/7" not in r.stdout:
        print("FAIL demangle smoke"); return 1
    r = sh(["g++", "-std=c++17", "-O1"] + INCS +
           [os.path.join(ddir, "smoke_support.cc"), os.path.join(libd, "libLLVMSupport.a"),
            os.path.join(libd, "libLLVMDemangle.a"), "-lpthread", "-ldl",
            "-o", os.path.join(ddir, "smoke_support")])
    if r.returncode != 0: print("FAIL link smoke_support"); print(r.stderr[-1500:]); return 1
    r = sh([os.path.join(ddir, "smoke_support")])
    print(r.stdout, end="")
    if r.returncode != 0 or "SMOKE OK 10/10" not in r.stdout:
        print("FAIL support smoke"); return 1

    print("PROOF OK: llvm demangle %d/6 + support %d TUs direct-compiled (g++ 12.2 -std=c++17, no cmake/clang), libLLVMDemangle.a %d syms + libLLVMSupport.a %d syms, demangle smoke 7/7 + support smoke 10/10 pass"
          % (n_ok, sup_ok, dem_syms, sup_syms))
    return 0

if __name__ == "__main__":
    sys.exit(main())
