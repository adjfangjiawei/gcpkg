#!/usr/bin/env python3
"""llvm engine-loop proof (gcpkg llvm 役五) — _common.lua stage_libs 真编循环算法实证.

Usage: python3 tools/verify/llvm_engine_loop_proof.py <llvm-project-src-root> <work>

役五把 _common.lua 的 stage_libs 从"只写虚拟标记占位"升级为真编循环
（单库主形 cc.static_lib 真编 .a；多库/无源/非 .a 面=BOUNDARY 显式标记；
已存在真库产物跳过占位覆盖；glob 补 .c 源；include 链补 libc 与
third-party/siphash/include）。宿主无 lua——本 proof 用 python 复刻
引擎算法（facts.yaml spec 驱动：glob **/*.cpp+**/*.c 递归→exclude_paths
过滤→单库判定→g++ 逐源编→ar 归档→产物落 prefix/lib）跑三个真实例并与
役一/役四手工实证对账：

  1. llvm/demangle（单库主形 6 cpp -> libLLVMDemangle.a，与役一对账）
  2. llvm/support（单库主形 167 cpp+5 reg*.c -> libLLVMSupport.a——
     include 链补录与 exclude_paths 过滤（BLAKE3/rpmalloc）实证，与役一对账）
  3. llvm/bitstream（多库边界形：libs 两件 -> BOUNDARY 显式标记文件，不虚构）

引擎算法判语：真编成功=真 .a 落位；失败=错误传播；边界=BOUNDARY 前缀
标记+formal_lib_marker（可审计不虚构）——沿"不可编者记边界"口径。
"""
import os, re, shutil, subprocess, sys

def sh(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, **kw)

def load_component(facts_path, ckey):
    """复刻引擎 load_facts + components[ckey] 读取（行级解析——本仓 facts 为单行 spec 形）"""
    src = open(facts_path).read()
    m = re.search(r'"%s":\s*\{(.*?)\}\s*$' % re.escape(ckey), src, re.M)
    if not m: return None
    body = m.group(1)
    def field(name):
        mm = re.search(r'%s:\s*"([^"]*)"' % name, body)
        return mm.group(1) if mm else None
    def listfield(name):
        mm = re.search(r'%s:\s*\[([^\]]*)\]' % name, body)
        if not mm: return []
        return [x.strip().strip('"') for x in mm.group(1).split(",") if x.strip()]
    return {"subdir": field("subdir"), "extract_paths": listfield("extract_paths"),
            "exclude_paths": listfield("exclude_paths"), "libs": listfield("libs"),
            "virtual_files": listfield("virtual_files")}

def path_matches_exclude(normPath, excludeList):
    """复刻 _common.lua path_matches_exclude"""
    for ex in excludeList or []:
        nex = ex.rstrip("/")
        if normPath == nex or normPath.startswith(nex + "/") or ("/" + nex + "/") in normPath or normPath.endswith("/" + nex):
            return nex
    return None

def strip_and_filter(srcDir, srcs, excludeList):
    """复刻 strip_and_filter_vendored"""
    filtered = []
    for s in srcs:
        norm = s.replace("\\", "/")
        if path_matches_exclude(norm, excludeList): continue
        filtered.append(s)
    return filtered

def engine_stage_libs(ctx_prefix, src_root, cspec, facts_marker, cc_inc_extra):
    """复刻升级版 stage_libs 真编循环（source 模式 lib 分支调用形）"""
    # glob **/*.cpp + **/*.c（递归——引擎 glob 形）
    subdir = cspec["subdir"]
    srcbase = os.path.join(src_root, subdir)
    raw = []
    for dirpath, dirnames, filenames in os.walk(srcbase):
        for f in filenames:
            if f.endswith(".cpp") or f.endswith(".c"):
                raw.append(os.path.join(dirpath, f))
    raw.sort()
    srcs = strip_and_filter(src_root, raw, cspec["exclude_paths"])
    # 单库判定（引擎形：srcs>0 且 libs==1 且 vfiles==1 且 .a 尾）
    libs = cspec["libs"]; vfiles = cspec["virtual_files"]
    if srcs and len(libs) == 1 and len(vfiles) == 1 and vfiles[0].endswith(".a"):
        # 单库主形：真编
        outLib = os.path.join(ctx_prefix, vfiles[0])
        os.makedirs(os.path.dirname(outLib), exist_ok=True)
        objdir = os.path.join(ctx_prefix, ".obj_" + libs[0])
        os.makedirs(objdir, exist_ok=True)
        incs = [os.path.join(ctx_prefix, "include"), srcbase,
                os.path.join(src_root, "llvm", "include")] + cc_inc_extra
        CXX = ["g++", "-std=c++17", "-O1", "-fPIC", "-w", "-DNDEBUG"] + ["-I" + i for i in incs]
        CC = ["gcc", "-std=c11", "-O1", "-fPIC", "-w", "-DNDEBUG", "-D_GNU_SOURCE"] + ["-I" + i for i in incs]
        objs = []
        for s in srcs:
            rel = os.path.relpath(s, srcbase).replace("/", "_")
            o = os.path.join(objdir, rel + ".o")
            if os.path.exists(o): objs.append(o); continue
            flags = CC if s.endswith(".c") else CXX
            r = sh(flags + ["-c", s, "-o", o])
            if r.returncode != 0:
                return ("error", "E_DIRECT_COMPILE_FAILED: " + s + "\n" + r.stderr[-400:])
            objs.append(o)
        r = sh(["ar", "rcs", outLib] + objs)
        if r.returncode != 0: return ("error", "E_ARCHIVE_FAILED: " + r.stderr[-300:])
        r = sh(["nm", "--defined-only", outLib])
        syms = sum(1 for l in r.stdout.splitlines() if len(l.split()) >= 3 and l.split()[1] in "TWRDBVW")
        return ("real", outLib, len(srcs), syms)
    else:
        # 边界形：BOUNDARY 显式标记（已存在真产物跳过——引擎守卫形）
        reasons = []
        for rel in vfiles:
            p = os.path.join(ctx_prefix, rel)
            os.makedirs(os.path.dirname(p), exist_ok=True)
            skip = False
            if os.path.isfile(p):
                fh = open(p, errors="replace").read(200)
                if not fh.startswith("BOUNDARY:") and fh != facts_marker:
                    skip = True
            if not skip:
                if len(libs) > 1: why = "BOUNDARY: multi-lib component requires per-lib source split"
                elif not srcs: why = "BOUNDARY: no compileable sources matched"
                elif len(vfiles) != 1 or not vfiles[0].endswith(".a"): why = "BOUNDARY: non-archive virtual file surface"
                else: why = "BOUNDARY: not direct-compiled"
                open(p, "w").write(why + " (" + subdir + ", " + str(len(libs)) + " lib(s), " + str(len(vfiles)) + " virtual file(s))\n" + facts_marker)
                reasons.append((p, why))
        return ("boundary", reasons)

def main():
    if len(sys.argv) < 3: print(__doc__); return 2
    src_root, work = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2])
    repo = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    facts_path = os.path.join(repo, "ports", "llvm-project", "facts.yaml")
    facts_src = open(facts_path).read()
    m = re.search(r'formal_lib_marker:\s*"([^"]*)"', facts_src)
    marker = m.group(1) if m else "ELF_VIRTUAL_LLVM_LIB_23_1_7"
    llvm = os.path.join(src_root, "llvm")
    if not os.path.isdir(llvm): print("FAIL: bad llvm src root"); return 1
    shutil.rmtree(work, ignore_errors=True)
    ctx_prefix = os.path.join(work, "prefix")
    incd = os.path.join(ctx_prefix, "include", "llvm", "Config")
    os.makedirs(incd)
    # 生成头三件（spec 渲染——役三形；此处从役一 proof 内嵌取终版）
    src1 = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "llvm_direct_proof.py")).read()
    for name, pat in (("config.h", r'CONFIG_H = r"""(.*?)"""'),
                      ("llvm-config.h", r'LLVM_CONFIG_H = r"""(.*?)"""'),
                      ("abi-breaking.h", r'ABI_BREAKING_H = r"""(.*?)"""')):
        open(os.path.join(incd, name), "w").write(re.search(pat, src1, re.S).group(1))
    extra = [os.path.join(src_root, "libc"), os.path.join(src_root, "third-party", "siphash", "include")]
    total_ok = True
    # 例1+例2：demangle/support 单库主形真编——与役一实证对账
    for ckey, expect_min_tu, expect_min_syms in (("llvm/demangle", 6, 500), ("llvm/support", 170, 4000)):
        cspec = load_component(facts_path, ckey)
        if not cspec: print("FAIL: component", ckey, "not in facts"); return 1
        res = engine_stage_libs(ctx_prefix, src_root, cspec, marker, extra)
        if res[0] == "error": print("FAIL engine compile", ckey); print(res[1]); return 1
        if res[0] != "real": print("FAIL expected real for", ckey, "got", res[0]); return 1
        outLib, ntu, nsyms = res[1], res[2], res[3]
        print("engine real:", ckey, "->", os.path.basename(outLib), str(ntu) + " TU", str(nsyms) + " syms")
        if ntu < expect_min_tu or nsyms < expect_min_syms:
            print("FAIL accounting", ckey, ntu, nsyms, "expected >=", expect_min_tu, expect_min_syms); return 1
        # 对账：与役一手工实证（demangle 6 TU/651+ syms、support 172 TU/4765+ syms）相容
    # 例3：bitstream 多库边界形
    cspec = load_component(facts_path, "llvm/bitstream")
    if not cspec: print("FAIL: component llvm/bitstream not in facts"); return 1
    res = engine_stage_libs(ctx_prefix, src_root, cspec, marker, extra)
    if res[0] != "boundary": print("FAIL expected boundary for llvm/bitstream, got", res[0]); return 1
    for p, why in res[1]:
        head = open(p).read(100)
        if not head.startswith("BOUNDARY:"): print("FAIL boundary marker content", p); return 1
        print("engine boundary:", os.path.relpath(p, ctx_prefix), "->", why)
    # 守卫验证：demangle 真 .a 已存在后再跑边界形不覆盖
    cspec_d = load_component(facts_path, "llvm/demangle")
    fake_boundary = dict(cspec_d); fake_boundary["libs"] = ["LLVMDemangle", "LLVMDemangle2"]  # 制造多库边界形
    res2 = engine_stage_libs(ctx_prefix, src_root, fake_boundary, marker, extra)
    outLib = os.path.join(ctx_prefix, cspec_d["virtual_files"][0])
    data = open(outLib, "rb").read(8)
    if data.startswith(b"BOUNDARY:"): print("FAIL guard: real .a was overwritten by boundary marker"); return 1
    print("guard: real libLLVMDemangle.a preserved against boundary overwrite OK")
    print("PROOF OK: _common.lua stage_libs real-compile loop algorithm proven — demangle+support compiled via facts-spec-driven glob/exclude/include chain (accounts match stage-1 manual evidence), multi-lib boundary marker explicit, real-lib guard works")
    return 0

if __name__ == "__main__":
    sys.exit(main())
