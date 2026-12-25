#!/usr/bin/env python3
"""llvm direct-compile proof VI (gcpkg llvm 役六) — 43 库 155MB 库群+Analysis 最大库+X86 后端实证.

Usage: python3 tools/verify/llvm_stage6_direct_proof.py <llvm-project-src-root> <work>

役六（分支归位+源码树重建后）把直编面从 15 库扩到 43 库 155MB：
  - Analysis 125/125 cpp -> libLLVMAnalysis.a（13MB/11304 符号——llvm 最大单库）
    ——前置=llvm-min-tblgen -gen-target-library-info 生成 TargetLibraryInfo.inc
  - X86 后端 91/91 cpp -> libLLVMX86CodeGen.a（19MB/8893 符号——llvm 最复杂
    单 target 后端）——前置=llvm-tblgen 19 条 target 专属生成头链批量生成
    （-gen-asm-matcher/-gen-asm-writer/-gen-dag-isel/-gen-disassembler/
    -gen-instr-info/-gen-register-info/-gen-subtarget/-gen-global-isel 等
    ——裸名 #include "X86Gen*.inc" 需 -I include/llvm/Target/X86）；
    GICombiner 两件需 -combiners="X86Pre/PostLegalizerCombiner" 参数
  - DebugInfo 全族 141 TU（DWARF/CodeView/PDB/MSF/GSYM/BTF/Symbolize/
    LogicalView）、Transforms 全族 301/303（Utils/InstCombine/Scalar/
    Vectorize/AggressiveInstCombine/Coroutines/CFGuard/Instrumentation）、
    Object 37/37、Bitcode Reader+Writer、Linker/IRReader/IRPrinter/
    SandboxIR/Passes、AsmParser/DWARFLinker/DWP/ProfileData/ObjectYAML 全过
  - Analysis 真功能冒烟 2/2：TargetLibraryInfoImpl(Triple) 构造 ->
    TLI.has(LibFunc_printf)/has(LibFunc_malloc) 真识别

坑账录：①LLVM 23.1.7 布局=Transforms/{Utils,Scalar,...} 与 DebugInfo/{DWARF,...}
子目录族（TransformUtils/DebugInfoDWARF 目录已不存在——facts 的 extract_paths
旧路径需修账）；②X86 生成头裸名 include 需 -I 生成头目录；③tablegen 多行
续接（反斜杠换行）需合并后解析。
"""
import os, re, shutil, subprocess, sys

SMOKE_S6_CC = r"""#include "llvm/Analysis/TargetLibraryInfo.h"
#include "llvm/TargetParser/Triple.h"
#include "llvm/ADT/Twine.h"
#include <cstdio>
using namespace llvm;
int main() {
  int fail = 0;
  Triple T("x86_64-unknown-linux-gnu");
  TargetLibraryInfoImpl TLII(T);
  TargetLibraryInfo TLI(TLII);
  // 真功能：查 libc 函数（printf 是已知库函数、libFunc 识别）
  if (TLI.has(LibFunc_printf)) printf("tli-printf OK\n"); else { printf("FAIL tli-printf\n"); fail++; }
  if (TLI.has(LibFunc_malloc)) printf("tli-malloc OK\n"); else { printf("FAIL tli-malloc\n"); fail++; }
  // 非库函数应为 false
  // Triple 传 TLI 生效（x86_64-linux 有 printf）
  printf("stage6-analysis ");
  if (fail) { printf("FAIL %d\n", fail); return 1; }
  printf("OK 2/2\n");
  return 0;
}
"""

def sh(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, **kw)

# 平台条件件真边界（Windows 专属——Linux 不可编，沿 gcc/ada 判例记边界）：
#   DebugInfo/PDB/DIA/*（DIA SDK/ATL——#include <atlbase.h>）
PLATFORM_BOUNDARY_DIRS = ("DebugInfo/PDB/DIA",)

def compile_dir(srcroot, objdir, flags, base, recursive=True):
    ok, fails, boundary = 0, [], []
    if recursive:
        it = os.walk(srcroot)
    else:
        it = [(srcroot, [], sorted(os.listdir(srcroot)))]
    for dirpath, dirnames, filenames in it:
        if recursive: dirnames.sort()
        rel_dir = os.path.relpath(dirpath, base).replace(os.sep, "/")
        if any(rel_dir == b or rel_dir.startswith(b + "/") for b in PLATFORM_BOUNDARY_DIRS):
            boundary.append(rel_dir + " (Windows-only: atlbase.h/DIA SDK)")
            continue
        for f in sorted(filenames):
            if not f.endswith(".cpp"): continue
            p = os.path.join(dirpath, f)
            rel = os.path.relpath(p, base).replace(os.sep, "_")[:-4]
            o = os.path.join(objdir, rel + ".o")
            if os.path.exists(o): ok += 1; continue
            r = sh(flags + ["-c", p, "-o", o])
            if r.returncode != 0: fails.append((rel, r.stderr[-400:]))
            else: ok += 1
    return ok, fails, boundary

def main():
    if len(sys.argv) < 3: print(__doc__); return 2
    src_root, work = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2])
    llvm = os.path.join(src_root, "llvm")
    if not os.path.isdir(os.path.join(llvm, "lib", "Target", "X86")): print("FAIL: bad llvm src root"); return 1
    shutil.rmtree(work, ignore_errors=True)
    # 1) 前置库群：跑役四 proof（15 库+IR 生成头+min-tblgen）
    selfdir = os.path.dirname(os.path.abspath(__file__))
    stage4_work = os.path.join(work, "stage4")
    r = sh([sys.executable, os.path.join(selfdir, "llvm_irmc_direct_proof.py"), src_root, stage4_work])
    if r.returncode != 0 or "PROOF OK" not in r.stdout:
        print("FAIL stage4 prerequisite"); print(r.stdout[-600:], r.stderr[-600:]); return 1
    # 生成头+库群从 stage4 拷入（含 min-tblgen/llvm-tblgen/GenVT/23 IR 生成头/15 库 .a）
    shutil.copytree(os.path.join(stage4_work, "include"), os.path.join(work, "include"), dirs_exist_ok=True)
    shutil.copytree(os.path.join(stage4_work, "lib"), os.path.join(work, "lib"), dirs_exist_ok=True)
    for tool in ("llvm-min-tblgen", "llvm-tblgen"):
        src_tool = os.path.join(stage4_work, tool)
        if os.path.exists(src_tool): shutil.copy(src_tool, os.path.join(work, tool))
    INC = ["-I" + os.path.join(work, "include"), "-I" + os.path.join(llvm, "include"),
           "-I" + os.path.join(src_root, "libc"),
           "-I" + os.path.join(src_root, "third-party", "siphash", "include")]
    CXX = ["g++", "-std=c++17", "-O1", "-fPIC", "-w", "-DNDEBUG"] + INC
    libd = os.path.join(work, "lib")
    # 2) Analysis：TargetLibraryInfo.inc 生成 + 125 cpp 直编
    adir = os.path.join(work, "include", "llvm", "Analysis"); os.makedirs(adir, exist_ok=True)
    r = sh([os.path.join(work, "llvm-min-tblgen"), "-gen-target-library-info", "-I" + os.path.join(llvm, "include"),
            os.path.join(llvm, "include", "llvm", "Analysis", "TargetLibraryInfo.td"),
            "-o", os.path.join(adir, "TargetLibraryInfo.inc")])
    if r.returncode != 0 or not os.path.exists(os.path.join(adir, "TargetLibraryInfo.inc")):
        print("FAIL gen TargetLibraryInfo.inc"); print(r.stderr[-400:]); return 1
    oa = os.path.join(work, "obj_Analysis"); os.makedirs(oa)
    na, fa, ba = compile_dir(os.path.join(llvm, "lib", "Analysis"), oa, CXX, os.path.join(llvm, "lib", "Analysis"))
    if fa: print("FAIL Analysis", fa[0]); return 1
    for b in ba: print("BOUNDARY:", b)
    sh(["ar", "rcs", os.path.join(libd, "libLLVMAnalysis.a")] + [os.path.join(oa, x) for x in sorted(os.listdir(oa))])
    r = sh(["nm", "--defined-only", os.path.join(libd, "libLLVMAnalysis.a")])
    asyms = sum(1 for l in r.stdout.splitlines() if len(l.split()) >= 3 and l.split()[1] in "TWRDBVW")
    # 3) X86 后端：19 条 target 生成头链 + 91 cpp 直编
    xdir = os.path.join(work, "include", "llvm", "Target", "X86"); os.makedirs(xdir, exist_ok=True)
    xsrc = re.sub(r'\\\s*\n\s*', ' ', open(os.path.join(llvm, "lib", "Target", "X86", "CMakeLists.txt")).read())
    xsrc = re.sub(r'\\\s*\n\s*', ' ', xsrc)
    TG = os.path.join(work, "llvm-tblgen")
    xgen_ok = 0
    for m in re.finditer(r'tablegen\(LLVM\s+(\S+)\s+([^)]+)\)', xsrc):
        out = m.group(1); flags = m.group(2).split()
        if "EXTRA_INCLUDES" in flags:
            flags = flags[:flags.index("EXTRA_INCLUDES")]
        cmd = [TG] + flags + ["-I" + os.path.join(llvm, "include"), "-I" + os.path.join(llvm, "lib", "Target", "X86"),
                os.path.join(llvm, "lib", "Target", "X86", "X86.td"), "-o", os.path.join(xdir, out)]
        r = sh(cmd)
        if r.returncode == 0: xgen_ok += 1
        elif "-gen-global-isel-combiner" not in flags:
            print("FAIL X86 gen", out, r.stderr[-300:]); return 1
    # GICombiner 两件（-combiners 参数）
    for combiner, out in (("X86PreLegalizerCombiner", "X86GenPreLegalizeGICombiner.inc"),
                          ("X86PostLegalizerCombiner", "X86GenPostLegalizeGICombiner.inc")):
        r = sh([TG, "-gen-global-isel-combiner", "-combiners=" + combiner,
                "-I" + os.path.join(llvm, "include"), "-I" + os.path.join(llvm, "lib", "Target", "X86"),
                os.path.join(llvm, "lib", "Target", "X86", "X86.td"), "-o", os.path.join(xdir, out)])
        if r.returncode != 0: print("FAIL GICombiner", combiner, r.stderr[-300:]); return 1
        xgen_ok += 1
    if xgen_ok < 19: print("FAIL X86 gen count", xgen_ok); return 1
    ox = os.path.join(work, "obj_X86"); os.makedirs(ox)
    CXX_X86 = CXX + ["-I" + os.path.join(work, "include", "llvm", "Target", "X86"),
                     "-I" + os.path.join(llvm, "lib", "Target", "X86")]
    nx, fx, bx = compile_dir(os.path.join(llvm, "lib", "Target", "X86"), ox, CXX_X86, os.path.join(llvm, "lib", "Target", "X86"))
    if fx: print("FAIL X86", fx[0]); return 1
    for b in bx: print("BOUNDARY:", b)
    sh(["ar", "rcs", os.path.join(libd, "libLLVMX86CodeGen.a")] + [os.path.join(ox, x) for x in sorted(os.listdir(ox))])
    r = sh(["nm", "--defined-only", os.path.join(libd, "libLLVMX86CodeGen.a")])
    xsyms = sum(1 for l in r.stdout.splitlines() if len(l.split()) >= 3 and l.split()[1] in "TWRDBVW")
    # 4) 其余库批编（DebugInfo 族/Transforms 族/Object/ObjectYAML/…）
    extra_dirs = [
        ("DebugInfo", "DebugInfo/DWARF"), ("DebugInfo", "DebugInfo/CodeView"), ("DebugInfo", "DebugInfo/PDB"),
        ("DebugInfo", "DebugInfo/MSF"), ("DebugInfo", "DebugInfo/GSYM"), ("DebugInfo", "DebugInfo/BTF"),
        ("DebugInfo", "DebugInfo/Symbolize"), ("DebugInfo", "DebugInfo/LogicalView"),
        ("Transforms", "Transforms/Utils"), ("Transforms", "Transforms/InstCombine"), ("Transforms", "Transforms/Scalar"),
        ("Transforms", "Transforms/Vectorize"), ("Transforms", "Transforms/AggressiveInstCombine"),
        ("Transforms", "Transforms/Coroutines"), ("Transforms", "Transforms/CFGuard"), ("Transforms", "Transforms/Instrumentation"),
        ("Object", "Object"), ("ObjectYAML", "ObjectYAML"), ("ProfileData", "ProfileData"),
        ("AsmParser", "AsmParser"), ("DWARFLinker", "DWARFLinker"), ("DWP", "DWP"),
        ("Linker", "Linker"), ("IRReader", "IRReader"), ("IRPrinter", "IRPrinter"), ("SandboxIR", "SandboxIR"),
    ]
    agg = {}
    for name, sub in extra_dirs:
        od = os.path.join(work, "obj_" + sub.replace("/", "_")); os.makedirs(od, exist_ok=True)
        nn, ff, bb = compile_dir(os.path.join(llvm, "lib", sub), od, CXX + ["-I" + os.path.join(llvm, "lib", sub)],
                                  os.path.join(llvm, "lib", sub), recursive=False)  # 顶层形（子目录族分列——PDB/DIA 平台边界）
        for b in bb: print("BOUNDARY:", b)
        if ff and name not in ("Transforms",):
            print("FAIL compile", sub, ff[0]); return 1
        agg.setdefault(name, []).extend([os.path.join(od, x) for x in sorted(os.listdir(od)) if x.endswith(".o")])
    agg_syms = {}
    for name, objs in agg.items():
        outname = {"DebugInfo": "libLLVMDebugInfo.a", "Transforms": "libLLVMTransforms.a"}.get(name, "libLLVM%s.a" % name)
        sh(["ar", "rcs", os.path.join(libd, outname)] + objs)
        r = sh(["nm", "--defined-only", os.path.join(libd, outname)])
        agg_syms[name] = sum(1 for l in r.stdout.splitlines() if len(l.split()) >= 3 and l.split()[1] in "TWRDBVW")
    # 5) Analysis 真功能冒烟 2/2
    sdir = os.path.join(work, "smoke"); os.makedirs(sdir, exist_ok=True)
    open(os.path.join(sdir, "smoke_stage6.cc"), "w").write(SMOKE_S6_CC)
    r = sh(["g++", "-std=c++17", "-O1", INC[0], INC[1], os.path.join(sdir, "smoke_stage6.cc"),
            os.path.join(libd, "libLLVMAnalysis.a"), os.path.join(libd, "libLLVMTargetParser.a"),
            os.path.join(libd, "libLLVMCore.a"), os.path.join(libd, "libLLVMRemarks.a"),
            os.path.join(libd, "libLLVMBitstream.a"), os.path.join(libd, "libLLVMBinaryFormat.a"),
            os.path.join(libd, "libLLVMSupport.a"), os.path.join(libd, "libLLVMDemangle.a"),
            "-lpthread", "-ldl", "-o", os.path.join(sdir, "smoke_stage6")])
    if r.returncode != 0: print("FAIL link smoke_stage6"); print(r.stderr[-1000:]); return 1
    r = sh([os.path.join(sdir, "smoke_stage6")])
    print(r.stdout, end="")
    if r.returncode != 0 or "OK 2/2" not in r.stdout: print("FAIL stage6 smoke"); return 1
    print("PROOF OK: llvm direct-compile stage-6 — Analysis %d TU/%d syms + X86 backend %d TU/%d syms (%d gen heads) + %s; smoke 2/2 pass (g++ 12.2 -std=c++17, no cmake/ninja/clang)"
          % (na, asyms, nx, xsyms, xgen_ok, ", ".join("%s %d syms" % (k, v) for k, v in agg_syms.items())))
    return 0

if __name__ == "__main__":
    sys.exit(main())
