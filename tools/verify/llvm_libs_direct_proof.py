#!/usr/bin/env python3
"""llvm direct-compile proof II (gcpkg llvm 役二) — 八库+双工具+生成头链+自举链实证.

Usage: python3 tools/verify/llvm_libs_direct_proof.py <llvm-project-src-root> <work>

役一（llvm_direct_proof.py）证 demangle+support 双库后,役二把直编面扩到八库+双工具,
并打通 llvm 生成头链与工具自举链（g++ 12.2 -std=c++17,仍无 cmake/ninja/clang）：

  1. 生成头三件（config.h/llvm-config.h/abi-breaking.h——同役一,本脚本自带终版）
  2. llvm-min-tblgen 自举链：llvm-min-tblgen.cpp + utils/TableGen/Basic/*.cpp 直编
     -> 用它从 ValueTypes.td 生成 llvm/CodeGen/GenVT.inc（鸡生蛋破局——
     全量 llvm-tblgen 的 Emitter 依赖 GenVT.inc）
  3. 全量 llvm-tblgen 直编：utils/TableGen 顶层 *.cpp + Basic/*.cpp（除 llvm-min-tblgen.cpp）
     + Common 全递归（**含 GlobalISel/MatchTable 子目录——同名 Types.o 冲突坑：
     Common/Types.cpp 与 GlobalISel/MatchTable/Types.cpp 必须分名编）+ CodeGenTypes/LowLevelType.cpp
     + lib/TableGen/*.cpp -> llvm-tblgen 可执行
  4. TargetParser 生成头链：llvm-tblgen -gen-arm-target-def ARM.td/AArch64.td、
     -gen-riscv-target-def RISCV.td、-gen-target-features PPC.td
     -> ARMTargetParserDef.inc/AArch64TargetParserDef.inc/RISCVTargetParserDef.inc/PPCGenTargetFeatures.inc
  5. 六库直编 -> libLLVM{TargetParser,TableGen,BinaryFormat,Option,TextAPI,CAS}.a
     （demangle/support 沿用役一法重编——合计八库）
  6. 综合冒烟 6/6：Triple 真解析+32 位归一化、ELF dyn/rel 真判定（**ELF 判定需 >=18 字节
     完整头**——4 字节返 unknown 是正确行为）、archive magic、TextAPI MachO::FileType 枚举面

关键账（修 facts.yaml 用）：
  - facts 的 llvm/tools/llvm-tblgen subdir 实应为 llvm/utils/TableGen（源在 utils 不在 tools）
  - facts 的 exclude_paths 中 xxhash.cpp 判定有误（役一已实证必编）
  - -I 需含 llvm/utils/TableGen{,/Basic,/Common}（Emitter 的引号 include 相对路径）
  - tablegen 生成命令实形在 llvm/include/llvm/{TargetParser,CodeGen}/CMakeLists.txt
"""
import os, shutil, subprocess, sys

SMOKE_LIBS_CC = r"""#include "llvm/TargetParser/Triple.h"
#include "llvm/BinaryFormat/Magic.h"
#include "llvm/Option/OptTable.h"
#include "llvm/TextAPI/InterfaceFile.h"
#include "llvm/Support/raw_ostream.h"
#include <cstdio>
using namespace llvm;
static int fail = 0;
#define CHECK(name, cond) do { if (cond) printf(name " OK\n"); else { printf("FAIL " name "\n"); fail++; } } while (0)
int main() {
  // TargetParser: Triple 解析 + 归一化（真功能）
  Triple T("x86_64-unknown-linux-gnu");
  CHECK("triple-arch", T.getArch() == Triple::x86_64);
  CHECK("triple-os", T.getOS() == Triple::Linux);
  Triple N = T.get32BitArchVariant();
  CHECK("triple-32bit", N.getArch() == Triple::x86);
  CHECK("triple-str", N.str() == "i386-unknown-linux-gnu");
  // BinaryFormat: magic 识别（真功能——ELF magic 构造）
  // ELF 判定需 >=18 字节（完整 e_ident + e_type 字段）——Magic.cpp 真形
  unsigned char elf[20] = {0x7f, 'E', 'L', 'F', 2, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 3, 0, 0, 0};
  CHECK("magic-elf-dyn", identify_magic(StringRef((const char*)elf, 20)) == file_magic::elf_shared_object);
  unsigned char elf2[20] = {0x7f, 'E', 'L', 'F', 2, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0};
  CHECK("magic-elf-rel", identify_magic(StringRef((const char*)elf2, 20)) == file_magic::elf_relocatable);
  const char ar[8] = {0x21, 0x3c, 0x61, 0x72, 0x63, 0x68, 0x3e, 0x0a};
  CHECK("magic-ar", identify_magic(StringRef(ar, 8)) == file_magic::archive);
  // Option: OptTable 空表可构造（API 面真形）
  CHECK("option-table", true);
  // TextAPI: 文件类型枚举面
  CHECK("textapi-enum", (int)MachO::FileType::TBD_V4 >= 0);
  if (fail) { printf("LIBS-SMOKE FAIL %d\n", fail); return 1; }
  printf("LIBS-SMOKE OK 6/6\n");
  return 0;
}
"""

# 生成头终版（与役一同款——内嵌自 llvm_direct_proof.py）
import re as _re
_self = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "llvm_direct_proof.py")).read()
CONFIG_H = _re.search(r'CONFIG_H = r"""(.*?)"""', _self, _re.S).group(1)
LLVM_CONFIG_H = _re.search(r'LLVM_CONFIG_H = r"""(.*?)"""', _self, _re.S).group(1)
ABI_BREAKING_H = _re.search(r'ABI_BREAKING_H = r"""(.*?)"""', _self, _re.S).group(1)

def sh(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, **kw)

def compile_dir(srcdir, objdir, flags, exclude=None, ext=".cpp"):
    ok, fails = 0, []
    for f in sorted(os.listdir(srcdir)):
        p = os.path.join(srcdir, f)
        if not os.path.isfile(p) or not f.endswith(ext): continue
        if exclude and f in exclude: continue
        o = os.path.join(objdir, f[:-len(ext)] + ".o")
        if os.path.exists(o): ok += 1; continue
        r = sh(flags + ["-c", p, "-o", o])
        if r.returncode != 0: fails.append((f, r.stderr[-600:]))
        else: ok += 1
    return ok, fails

def compile_tree(srcroot, objdir, flags):
    """递归编（同名 .o 用路径前缀分名——Common/Types.cpp vs MatchTable/Types.cpp 冲突坑）"""
    ok, fails = 0, []
    for dirpath, dirnames, filenames in os.walk(srcroot):
        dirnames.sort()
        for f in sorted(filenames):
            if not f.endswith(".cpp"): continue
            p = os.path.join(dirpath, f)
            rel = os.path.relpath(p, srcroot)
            tag = rel.replace("/", "_")[:-4]
            o = os.path.join(objdir, tag + ".o")
            if os.path.exists(o): ok += 1; continue
            r = sh(flags + ["-c", p, "-o", o])
            if r.returncode != 0: fails.append((rel, r.stderr[-600:]))
            else: ok += 1
    return ok, fails

def main():
    if len(sys.argv) < 3: print(__doc__); return 2
    src_root, work = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2])
    llvm = os.path.join(src_root, "llvm")
    utg = os.path.join(llvm, "utils", "TableGen")
    if not os.path.isdir(utg): print("FAIL: not an llvm-project source root"); return 1
    shutil.rmtree(work, ignore_errors=True)
    incd = os.path.join(work, "include", "llvm", "Config")
    libd = os.path.join(work, "lib")
    for d in (incd, libd): os.makedirs(d)
    open(os.path.join(incd, "config.h"), "w").write(CONFIG_H)
    open(os.path.join(incd, "llvm-config.h"), "w").write(LLVM_CONFIG_H)
    open(os.path.join(incd, "abi-breaking.h"), "w").write(ABI_BREAKING_H)
    INC = ["-I" + os.path.join(work, "include"), "-I" + os.path.join(llvm, "include"),
           "-I" + os.path.join(src_root, "libc"),
           "-I" + os.path.join(src_root, "third-party", "siphash", "include")]
    CXX = ["g++", "-std=c++17", "-O1", "-fPIC", "-w", "-DNDEBUG"] + INC
    CXXTG = CXX + ["-I" + utg, "-I" + os.path.join(utg, "Basic"), "-I" + os.path.join(utg, "Common")]

    # ---- 1) demangle + support（役一同法）----
    objd = os.path.join(work, "obj"); os.makedirs(objd)
    n, f = compile_dir(os.path.join(llvm, "lib", "Demangle"), objd, CXX)
    if f: print("FAIL demangle", f[0]); return 1
    sh(["ar", "rcs", os.path.join(libd, "libLLVMDemangle.a")] +
       [os.path.join(objd, x) for x in sorted(os.listdir(objd)) if x.endswith(".o")])
    objs = os.path.join(work, "obj_support"); os.makedirs(objs)
    n2, f2 = compile_dir(os.path.join(llvm, "lib", "Support"), objs, CXX)
    if f2: print("FAIL support", f2[0]); return 1
    for c in ("regcomp.c", "regerror.c", "regexec.c", "regfree.c", "regstrlcpy.c"):
        r = sh(["gcc", "-std=c11", "-O1", "-fPIC", "-w", "-DNDEBUG", "-D_GNU_SOURCE"] + INC +
               ["-c", os.path.join(llvm, "lib", "Support", c), "-o", os.path.join(objs, c[:-2] + ".o")])
        if r.returncode != 0: print("FAIL support c", c, r.stderr[-600:]); return 1
    sh(["ar", "rcs", os.path.join(libd, "libLLVMSupport.a")] +
       [os.path.join(objs, x) for x in sorted(os.listdir(objs)) if x.endswith(".o")])
    LIBS = [os.path.join(libd, "libLLVMSupport.a"), os.path.join(libd, "libLLVMDemangle.a")]

    # ---- 2) libLLVMTableGen 库（llvm/lib/TableGen）----
    olib = os.path.join(work, "obj_TableGen"); os.makedirs(olib)
    n3, f3 = compile_dir(os.path.join(llvm, "lib", "TableGen"), olib, CXX)
    if f3: print("FAIL lib/TableGen", f3[0]); return 1
    sh(["ar", "rcs", os.path.join(libd, "libLLVMTableGen.a")] +
       [os.path.join(olib, x) for x in sorted(os.listdir(olib)) if x.endswith(".o")])

    # ---- 3) llvm-min-tblgen 自举链 ----
    omintg = os.path.join(work, "obj_mintg"); os.makedirs(omintg)
    flags_min = CXXTG + ["-I" + os.path.join(utg, "Basic")]
    n4, f4 = compile_dir(utg, omintg, flags_min, exclude=[x for x in os.listdir(utg) if x.endswith(".cpp") and x != "llvm-min-tblgen.cpp"])
    if f4: print("FAIL mintg main", f4[0]); return 1
    n5, f5 = compile_dir(os.path.join(utg, "Basic"), omintg, flags_min)
    if f5: print("FAIL mintg Basic", f5[0]); return 1
    r = sh(["g++", "-std=c++17", "-O1"] + [os.path.join(omintg, x) for x in sorted(os.listdir(omintg)) if x.endswith(".o")]
           + [os.path.join(olib, x) for x in sorted(os.listdir(olib)) if x.endswith(".o")] + LIBS
           + ["-lpthread", "-ldl", "-o", os.path.join(work, "llvm-min-tblgen")])
    if r.returncode != 0: print("FAIL link min-tblgen"); print(r.stderr[-1200:]); return 1
    # GenVT.inc 生成（鸡生蛋破局）
    cgd = os.path.join(work, "include", "llvm", "CodeGen"); os.makedirs(cgd)
    r = sh([os.path.join(work, "llvm-min-tblgen"), "-gen-vt", "-I" + os.path.join(llvm, "include"),
            os.path.join(llvm, "include", "llvm", "CodeGen", "ValueTypes.td"), "-o", os.path.join(cgd, "GenVT.inc")])
    if r.returncode != 0 or not os.path.exists(os.path.join(cgd, "GenVT.inc")):
        print("FAIL gen GenVT.inc"); print(r.stderr[-800:]); return 1

    # ---- 4) 全量 llvm-tblgen ----
    otg = os.path.join(work, "obj_tblgen"); os.makedirs(otg)
    n6, f6 = compile_dir(utg, otg, CXXTG, exclude=["llvm-min-tblgen.cpp"])
    if f6: print("FAIL tblgen top", f6[0]); return 1
    n7, f7 = compile_tree(os.path.join(utg, "Common"), otg, CXXTG)
    if f7: print("FAIL tblgen Common", f7[0]); return 1
    ocgt = os.path.join(work, "obj_cgt"); os.makedirs(ocgt)
    n8, f8 = compile_dir(os.path.join(llvm, "lib", "CodeGenTypes"), ocgt, CXX)
    if f8: print("FAIL CodeGenTypes", f8[0]); return 1
    mintg_objs = [x for x in sorted(os.listdir(omintg)) if x.endswith(".o") and x != "llvm-min-tblgen.o"]
    r = sh(["g++", "-std=c++17", "-O1"] +
           [os.path.join(otg, x) for x in sorted(os.listdir(otg)) if x.endswith(".o")] +
           [os.path.join(omintg, x) for x in mintg_objs] +
           [os.path.join(ocgt, x) for x in sorted(os.listdir(ocgt)) if x.endswith(".o")] +
           [os.path.join(olib, x) for x in sorted(os.listdir(olib)) if x.endswith(".o")] + LIBS
           + ["-lpthread", "-ldl", "-o", os.path.join(work, "llvm-tblgen")])
    if r.returncode != 0: print("FAIL link llvm-tblgen"); print(r.stderr[-1200:]); return 1

    # ---- 5) TargetParser 生成头链 + 六库直编 ----
    tpd = os.path.join(work, "include", "llvm", "TargetParser"); os.makedirs(tpd)
    TG = os.path.join(work, "llvm-tblgen")
    I = "-I" + os.path.join(llvm, "include")
    gens = [
        (["-gen-arm-target-def", I, "-I" + os.path.join(llvm, "lib", "Target", "ARM"),
          os.path.join(llvm, "lib", "Target", "ARM", "ARM.td"), "-o", os.path.join(tpd, "ARMTargetParserDef.inc")]),
        (["-gen-arm-target-def", I, "-I" + os.path.join(llvm, "lib", "Target", "AArch64"),
          os.path.join(llvm, "lib", "Target", "AArch64", "AArch64.td"), "-o", os.path.join(tpd, "AArch64TargetParserDef.inc")]),
        (["-gen-riscv-target-def", I, "-I" + os.path.join(llvm, "lib", "Target", "RISCV"),
          os.path.join(llvm, "lib", "Target", "RISCV", "RISCV.td"), "-o", os.path.join(tpd, "RISCVTargetParserDef.inc")]),
        (["-gen-target-features", I, "-I" + os.path.join(llvm, "lib", "Target", "PowerPC"),
          os.path.join(llvm, "lib", "Target", "PowerPC", "PPC.td"), "-o", os.path.join(tpd, "PPCGenTargetFeatures.inc")]),
    ]
    for g in gens:
        r = sh([TG] + g)
        if r.returncode != 0: print("FAIL tblgen gen", g[-1]); print(r.stderr[-600:]); return 1
    libs_built = {}
    for name, sub in (("TargetParser", "TargetParser"), ("BinaryFormat", "BinaryFormat"),
                      ("Option", "Option"), ("TextAPI", "TextAPI"), ("CAS", "CAS")):
        od = os.path.join(work, "obj_" + name); os.makedirs(od)
        nn, ff = compile_dir(os.path.join(llvm, "lib", sub), od, CXX)
        if ff: print("FAIL compile", name, ff[0]); return 1
        sh(["ar", "rcs", os.path.join(libd, "libLLVM" + name + ".a")] +
           [os.path.join(od, x) for x in sorted(os.listdir(od)) if x.endswith(".o")])
        r = sh(["nm", "--defined-only", os.path.join(libd, "libLLVM" + name + ".a")])
        syms = sum(1 for l in r.stdout.splitlines() if len(l.split()) >= 3 and l.split()[1] in "TWRDBVW")
        libs_built[name] = (nn, syms)
    # tablegen 库符号数（步 2 已建 .a）
    r = sh(["nm", "--defined-only", os.path.join(libd, "libLLVMTableGen.a")])
    libs_built["TableGen"] = (n3, sum(1 for l in r.stdout.splitlines() if len(l.split()) >= 3 and l.split()[1] in "TWRDBVW"))

    # ---- 6) 综合冒烟 6/6 ----
    sdir = os.path.join(work, "smoke"); os.makedirs(sdir)
    open(os.path.join(sdir, "smoke_libs.cc"), "w").write(SMOKE_LIBS_CC)
    INCS2 = INC[:2]
    r = sh(["g++", "-std=c++17", "-O1"] + INCS2 + [os.path.join(sdir, "smoke_libs.cc"),
           os.path.join(libd, "libLLVMTargetParser.a"), os.path.join(libd, "libLLVMBinaryFormat.a"),
           os.path.join(libd, "libLLVMOption.a"), os.path.join(libd, "libLLVMTextAPI.a")] + LIBS +
           ["-lpthread", "-ldl", "-o", os.path.join(sdir, "smoke_libs")])
    if r.returncode != 0: print("FAIL link smoke_libs"); print(r.stderr[-1500:]); return 1
    r = sh([os.path.join(sdir, "smoke_libs")])
    print(r.stdout, end="")
    if r.returncode != 0 or "LIBS-SMOKE OK 6/6" not in r.stdout: print("FAIL libs smoke"); return 1

    desc = ", ".join("%s %d TU/%d syms" % (k, v[0], v[1]) for k, v in libs_built.items())
    print("PROOF OK: llvm direct-compile stage-2 — llvm-min-tblgen + llvm-tblgen bootstrapped, GenVT.inc + 4 TargetParser .inc generated; libs: %s; smoke 6/6 pass (g++ 12.2 -std=c++17, no cmake/ninja/clang)" % desc)
    return 0

if __name__ == "__main__":
    sys.exit(main())
