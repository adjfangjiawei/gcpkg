#!/usr/bin/env bash
# Comprehensive verification of gcpkg ABI governance, 4-tier compatibility-driven
# migration, graph & ELF conflict detection, multi-variant coexistence, and
# deterministic hash locking (--frozen-lockfile).
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
GCPKG="$REPO/build/bin/gcpkg"
TEST_ROOT="/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/abi-migration-compat"
GLOBAL_STORE="/mnt/f/SoftwareDevelop/gcpkg/gcpkgstore"

echo "=== 1. luac5.4 syntax check on all microkernel Lua modules ==="
luac5.4 -p "$REPO"/lua/gcpkg/*.lua "$REPO"/lua/gcpkg/build/*.lua
echo "LUAC_OK"

echo "=== 2. Live host environment profile (gcpkg env) ==="
"$GCPKG" env --store "$GLOBAL_STORE"

echo "=== 3. Unit tests: 4-tier migration lattice, ELF audit (incl. live CUDA Ring-3), Gate 1 & Gate 2 conflict detection ==="
rm -rf "$TEST_ROOT"
mkdir -p "$TEST_ROOT/ports/pure-c-lib" "$TEST_ROOT/ports/cpp-lib" "$TEST_ROOT/store" \
         "$TEST_ROOT/proj-a" "$TEST_ROOT/proj-b" "$TEST_ROOT/proj-c"

cat > "$TEST_ROOT/unit.lua" <<'LUA'
local abi = require("gcpkg.abi")
local hf = require("gcpkg.host_facts")
local elf = require("gcpkg.elf")
local compat = require("gcpkg.compat")

-- 3.1 Numeric version compare
assert(abi.cmp_version("2.17", "2.9") > 0, "numeric version compare failed: 2.17 > 2.9")
assert(abi.cmp_version("2.39", "2.39") == 0, "equal version compare failed")
assert(abi.cmp_version("2.31", "2.39") < 0, "2.31 < 2.39 failed")

-- 3.2 Host facts live collection
local facts = hf.collect()
assert(facts.os == "linux", "expected linux host")
assert(facts.libc == "glibc" or facts.libc == "musl", "expected glibc or musl")
assert(facts.cpu_level and facts.cpu_level ~= "", "expected cpu_level")
print("HOST_FACTS_OK: " .. facts.os .. "/" .. facts.arch .. " libc=" .. facts.libc .. "@" .. tostring(facts.libc_version) .. " isa=" .. facts.cpu_level)

-- 3.3 Real ELF audit on freshly built Ring-3 CUDA library (cv-cuda--cvcuda) if present in global store
local cvcudaLib = "/mnt/f/SoftwareDevelop/gcpkg/gcpkgstore/pkg/cv-cuda--cvcuda-0.19.0/lib/x86_64-linux-gnu/libcvcuda.so"
if require("gcpkg.fs").isfile(cvcudaLib) then
    local cuAudit = elf.inspect_file(cvcudaLib)
    assert(cuAudit and cuAudit.highest_ring == 3, "cv-cuda must be classified as Ring 3 (got " .. tostring(cuAudit and cuAudit.highest_ring) .. ")")
    assert(cuAudit.has_nv_fatbin == true, "cv-cuda must detect .nv_fatbin")
    print("LIVE_CUDA_ELF_AUDIT_OK: ring=" .. cuAudit.highest_ring .. " fatbin=" .. tostring(cuAudit.has_nv_fatbin) .. " sms=[" .. table.concat(cuAudit.cuda_sms, ",") .. "]")
end

-- 3.4 4-tier migration decision matrix
local hostModern = {
    os = "linux", arch = "x86_64", libc = "glibc", libc_version = "2.39",
    interp = "/lib64/ld-linux-x86-64.so.2", cxx_stdlib = "libstdc++",
    max_glibcxx = "3.4.32", cpu_level = "x86-64-v3",
    cpu_flags = { sse=true, sse2=true, sse3=true, ssse3=true, sse4_1=true, sse4_2=true,
                  popcnt=true, cx16=true, avx=true, avx2=true, fma=true, bmi1=true, bmi2=true, f16c=true, movbe=true, abm=true },
    has_libnuma = true, libnuma_soname = "libnuma.so.1",
    gpu = { nvidia = { driver_max_cuda = "13.0", gpu_sms = { "sm_89" } } },
}
local hostOldGlibc = {
    os = "linux", arch = "x86_64", libc = "glibc", libc_version = "2.28",
    interp = "/lib64/ld-linux-x86-64.so.2", cxx_stdlib = "libstdc++",
    max_glibcxx = "3.4.25", cpu_level = "x86-64-v2",
    cpu_flags = { sse=true, sse2=true, sse3=true, ssse3=true, sse4_1=true, sse4_2=true, popcnt=true, cx16=true },
    has_libnuma = false, gpu = {},
}
local hostMusl = {
    os = "linux", arch = "x86_64", libc = "musl", libc_version = "1.2.5",
    interp = "/lib/ld-musl-x86_64.so.1", cpu_level = "x86-64-v3",
    cpu_flags = hostModern.cpu_flags, has_libnuma = false, gpu = {},
}

-- Case A: Compatible glibc upward (2.28 -> 2.39), NO old RPATH, NO text prefix -> Level 0 reuse-direct (ZERO patchelf!)
local artClean = {
    name = "demo", version = "1.0", scope = "store", abi_surface = "cxx", compat_ring = 1,
    abi = { os = "linux", arch = "x86_64", libc = "glibc", cxx_stdlib = "libstdc++", isa = "x86-64-v2" },
    relocation = { needs_prefix_rewrite = false, elf_count = 1 },
    elf_audit = { elf_count = 1, static_only = false, interps = { "/lib64/ld-linux-x86-64.so.2" },
                  needed = { "libc.so.6" }, rpaths = { "$ORIGIN/../lib" }, has_old_store_rpath = false,
                  max_glibc = "2.28", max_glibcxx = "3.4.25", libc_flavors = { "glibc" }, highest_ring = 1 },
}
local cA = abi.compare(artClean, hostModern, { old_store = "/old", new_store = "/new" })
assert(cA.decision == "reuse-direct" and not cA.needs_patchelf, "Case A expected reuse-direct, got " .. cA.decision)

-- Case B: Compatible ABI, text .pc prefix only -> Level 1 rewrite-prefix (ZERO patchelf!)
artClean.relocation.needs_prefix_rewrite = true
local cB = abi.compare(artClean, hostModern, { old_store = "/old", new_store = "/new" })
assert(cB.decision == "rewrite-prefix" and not cB.needs_patchelf, "Case B expected rewrite-prefix, got " .. cB.decision)

-- Case C: Compatible ABI, actual old_store RPATH -> Level 2 patchelf
artClean.elf_audit.has_old_store_rpath = true
artClean.elf_audit.rpaths = { "/old/pkg/demo-1.0/lib" }
local cC = abi.compare(artClean, hostModern, { old_store = "/old", new_store = "/new" })
assert(cC.decision == "patchelf" and cC.needs_patchelf, "Case C expected patchelf, got " .. cC.decision)

-- Case D: glibc downgrade (2.38 -> 2.28) -> Level 3 rebuild (E_GLIBC_VERSION_TOO_NEW)
local artNewGlibc = {
    name = "demo", version = "1.0", scope = "store", abi_surface = "c", compat_ring = 1,
    abi = { os = "linux", arch = "x86_64", libc = "glibc", isa = "x86-64-v2" },
    elf_audit = { elf_count = 1, max_glibc = "2.38", libc_flavors = { "glibc" }, highest_ring = 1 },
}
local cD = abi.compare(artNewGlibc, hostOldGlibc, { old_store = "/old", new_store = "/new" })
assert(cD.decision == "rebuild" and cD.reasons[1].code == "E_GLIBC_VERSION_TOO_NEW", "Case D expected E_GLIBC_VERSION_TOO_NEW")

-- Case E: glibc -> musl -> Level 3 rebuild (E_LIBC_MISMATCH)
local cE = abi.compare(artNewGlibc, hostMusl, {})
assert(cE.decision == "rebuild" and cE.reasons[1].code == "E_LIBC_MISMATCH", "Case E expected E_LIBC_MISMATCH")

-- Case F: AVX-512 artifact -> AVX2-only host -> Level 3 rebuild (E_ISA_INCOMPATIBLE)
local artAvx512 = {
    name = "simd", version = "1.0", scope = "store", abi_surface = "c", compat_ring = 1,
    abi = { os = "linux", arch = "x86_64", libc = "glibc", isa = "x86-64-v4" },
    elf_audit = { elf_count = 1, max_glibc = "2.28", libc_flavors = { "glibc" }, isa_levels = { "x86-64-v4" }, highest_ring = 1 },
}
local cF = abi.compare(artAvx512, hostModern, {})
assert(cF.decision == "rebuild" and cF.reasons[1].code == "E_ISA_INCOMPATIBLE", "Case F expected E_ISA_INCOMPATIBLE")

-- Case G: Ring-2 libnuma.so.1 -> host without libnuma -> Level 3 rebuild (E_NUMA_INCOMPATIBLE)
local artNuma = {
    name = "numalib", version = "1.0", scope = "store", abi_surface = "c", compat_ring = 2,
    abi = { os = "linux", arch = "x86_64", libc = "glibc", isa = "x86-64-v2" },
    elf_audit = { elf_count = 1, max_glibc = "2.28", needed = { "libc.so.6", "libnuma.so.1" }, libc_flavors = { "glibc" }, highest_ring = 2 },
}
local cG = abi.compare(artNuma, hostOldGlibc, {})
assert(cG.decision == "rebuild" and cG.reasons[1].code == "E_NUMA_INCOMPATIBLE", "Case G expected E_NUMA_INCOMPATIBLE")

-- Case H: Ring-3 CUDA sm_90 SASS-only -> sm_89 GPU -> Level 3 rebuild (E_CUDA_SM_MISMATCH)
local artCuda90 = {
    name = "cv-cuda", version = "0.19.0", scope = "store", abi_surface = "cxx", compat_ring = 3,
    abi = { os = "linux", arch = "x86_64", libc = "glibc", cxx_stdlib = "libstdc++", isa = "x86-64-v2", cuda_version = "13.0" },
    elf_audit = { elf_count = 1, max_glibc = "2.28", has_nv_fatbin = true, cuda_sms = { "sm_90" }, cuda_ptx = {},
                  needed = { "libc.so.6", "libcudart.so.13" }, libc_flavors = { "glibc" }, highest_ring = 3 },
}
local cH = abi.compare(artCuda90, hostModern, {})
assert(cH.decision == "rebuild" and cH.reasons[1].code == "E_CUDA_SM_MISMATCH", "Case H expected E_CUDA_SM_MISMATCH")

-- Case I: Ring-3 CUDA sm_80 + PTX compute_80 -> sm_89 GPU -> reuse-direct + W_CUDA_PTX_JIT warning!
artCuda90.elf_audit.cuda_sms = { "sm_80" }
artCuda90.elf_audit.cuda_ptx = { "compute_80" }
local cI = abi.compare(artCuda90, hostModern, {})
assert(cI.decision == "reuse-direct" and #cI.warnings == 1 and cI.warnings[1].code == "W_CUDA_PTX_JIT",
       "Case I expected reuse-direct + W_CUDA_PTX_JIT, got " .. cI.decision)

-- Case J: Ring-3 CUDA -> CPU-only host -> Level 3 rebuild (E_DRIVER_ABI_MISMATCH)
local cJ = abi.compare(artCuda90, hostOldGlibc, {})
assert(cJ.decision == "rebuild" and cJ.reasons[1].code == "E_DRIVER_ABI_MISMATCH", "Case J expected E_DRIVER_ABI_MISMATCH")

-- Case K: Ring-3 dlopen-stub (dcgm) -> CPU-only host -> reuse-direct!
local artDcgmStub = {
    name = "dcgm--nvidia", version = "4.7.0", scope = "store", abi_surface = "c", compat_ring = 3,
    driver_binding = "dlopen-stub",
    abi = { os = "linux", arch = "x86_64", libc = "glibc", isa = "x86-64-v2" },
    elf_audit = { elf_count = 0, highest_ring = 0 },
}
local cK = abi.compare(artDcgmStub, hostOldGlibc, {})
assert(cK.decision == "reuse-direct", "Case K expected reuse-direct for dlopen-stub")

print("MIGRATION_4TIER_MATRIX_ALL_11_CASES_OK")

-- 3.5 Gate 1 Graph conflict checks (musl+glibc, libc+++libstdc++, diamond version, pure-C sharing!)
local rep1 = compat.check_graph({
    { name = "zlib--madler", version = "1.3.1", key = "zlib--madler-1.3.1", abi_surface = "c",
      abi = { libc = "glibc", cxx_stdlib = "c", isa = "x86-64-v2" } },
    { name = "fmt--fmtlib", version = "11.1.4", key = "fmt--fmtlib-11.1.4-libcxx", abi_surface = "cxx",
      abi = { libc = "glibc", cxx_stdlib = "libc++", isa = "x86-64-v2" } },
}, { libc = "glibc", cxx_stdlib = "libc++", isa = "x86-64-v2" }, hostModern)
assert(rep1.ok, "pure-C glibc dep MUST be allowed inside libc++ project: " .. compat.format_report(rep1))

local rep2 = compat.check_graph({
    { name = "liba", version = "1.0", key = "liba-1.0-musl", abi_surface = "c", abi = { libc = "musl" } },
    { name = "libb", version = "1.0", key = "libb-1.0", abi_surface = "cxx", abi = { libc = "glibc", cxx_stdlib = "libstdc++" } },
    { name = "liba", version = "2.0", key = "liba-2.0-musl", abi_surface = "c", abi = { libc = "musl" } },
}, { libc = "musl", cxx_stdlib = "libc++" }, hostMusl)
assert(not rep2.ok, "expected conflicts for musl+glibc + libc+++libstdc++ + diamond version")
local txt = compat.format_report(rep2, "synthetic conflict check")
assert(txt:find("E_LIBC_CONFLICT", 1, true), "missing E_LIBC_CONFLICT in:\n" .. txt)
assert(txt:find("E_CXX_STDLIB_CONFLICT", 1, true), "missing E_CXX_STDLIB_CONFLICT in:\n" .. txt)
assert(txt:find("E_DIAMOND_VERSION_CONFLICT", 1, true), "missing E_DIAMOND_VERSION_CONFLICT in:\n" .. txt)

-- 3.6 Gate 2 Post-build ELF leak check
local leak = compat.verify_artifact({
    name = "rogue", version = "1.0", abi_surface = "cxx",
    elf_audit = { libc_flavors = { "glibc" }, cxx_runtimes = { "libstdc++" }, needed = { "libc.so.6", "libstdc++.so.6" } },
}, { libc = "musl", cxx_stdlib = "libc++" })
assert(not leak.ok, "expected Gate 2 leak error")
local ltxt = compat.format_report(leak)
assert(ltxt:find("E_LIBC_LEAK", 1, true) and ltxt:find("E_CXX_STDLIB_LEAK", 1, true), "missing leak codes:\n" .. ltxt)

print("GATE1_AND_GATE2_CONFLICT_DETECTION_OK")
LUA

mkdir -p "$TEST_ROOT/unit-proj"
cat > "$TEST_ROOT/unit-proj/gcpkg.yaml" <<'YAML'
schema: 1
project: unit-runner
dependencies: []
YAML

cat > "$TEST_ROOT/unit-proj/gcpkg.lua" <<'LUA'
return {
    name = "unit-runner",
    build = function()
        gcpkg.sys.loadchunk("/mnt/f/SoftwareDevelop/gcpkg/gcpkgtest/abi-migration-compat/unit.lua")
        return {}
    end,
}
LUA

"$GCPKG" build -C "$TEST_ROOT/unit-proj" --ports "$TEST_ROOT/ports" --store "$TEST_ROOT/store"

echo "=== 4. Live multi-project coexistence + pure-C dedup + --frozen-lockfile hash locking ==="

# Port 1: pure-c-lib (abi_surface = "c")
cat > "$TEST_ROOT/ports/pure-c-lib/features.yaml" <<'YAML'
schema: 1
port: pure-c-lib
abi_surface: c
features: {}
YAML

cat > "$TEST_ROOT/ports/pure-c-lib/build.lua" <<'LUA'
local cc = require("gcpkg.build.cc")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return {
    name = "pure-c-lib",
    version = "1.0.0",
    abi_surface = "c",
    dependencies = {},
    build = function(ctx)
        fs.mkdirs(util.join(ctx.prefix, "include"))
        fs.mkdirs(util.join(ctx.prefix, "lib"))
        local hdr = "int pure_c_val(void);\n"
        local src = "int pure_c_val(void) { return 42; }\n"
        fs.write(util.join(ctx.prefix, "include", "pure_c.h"), hdr)
        local cpath = util.join(ctx.build_dir, "pure_c.c")
        fs.write(cpath, src)
        local objs = cc.compile {
            sources = { cpath },
            flags = { "-fPIC" },
            cwd = ctx.build_dir,
            outdir = util.join(ctx.build_dir, "obj"),
            compiler = ctx.compiler.wrapper_cc,
            exec = ctx.exec, record = ctx.record, log = ctx.log, tag = "pure-c-lib",
        }
        ctx.exec({ "ar", "rcs", util.join(ctx.prefix, "lib", "libpure_c.a"), objs[1] }, { cwd = ctx.build_dir, log = ctx.log })
        return {
            includes = { util.join(ctx.prefix, "include") },
            libdirs = { util.join(ctx.prefix, "lib") },
            libs = { "pure_c" },
        }
    end,
}
LUA

# Port 2: cpp-lib (abi_surface = "cxx", depends on pure-c-lib)
cat > "$TEST_ROOT/ports/cpp-lib/features.yaml" <<'YAML'
schema: 1
port: cpp-lib
abi_surface: cxx
features: {}
YAML

cat > "$TEST_ROOT/ports/cpp-lib/build.lua" <<'LUA'
local cc = require("gcpkg.build.cc")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return {
    name = "cpp-lib",
    version = "1.0.0",
    abi_surface = "cxx",
    dependencies = { "pure-c-lib" },
    build = function(ctx)
        fs.mkdirs(util.join(ctx.prefix, "include"))
        fs.mkdirs(util.join(ctx.prefix, "lib"))
        local tag = (ctx.options and ctx.options.defines and ctx.options.defines.TAG_VAL) or "7"
        fs.write(util.join(ctx.prefix, "include", "cpp_lib.hpp"),
                 "#include <string>\nstd::string cpp_tag();\n")
        local spath = util.join(ctx.build_dir, "cpp_lib.cpp")
        fs.write(spath,
                 '#include "cpp_lib.hpp"\nextern "C" {\n#include <pure_c.h>\n}\n' ..
                 'std::string cpp_tag() { return std::to_string(pure_c_val() + ' .. tostring(tag) .. '); }\n')
        local flags = { "-std=c++17", "-fPIC" }
        if ctx.env and ctx.env.CXXFLAGS then
            for tok in ctx.env.CXXFLAGS:gmatch("%S+") do flags[#flags + 1] = tok end
        end
        local objs = cc.compile {
            sources = { spath },
            includes = util.concat({ util.join(ctx.prefix, "include") }, ctx.includes or {}),
            flags = flags,
            cwd = ctx.build_dir,
            outdir = util.join(ctx.build_dir, "obj"),
            compiler = ctx.compiler.wrapper_cxx,
            cxx = true,
            exec = ctx.exec, record = ctx.record, log = ctx.log, tag = "cpp-lib",
        }
        ctx.exec({ "ar", "rcs", util.join(ctx.prefix, "lib", "libcpp_lib.a"), objs[1] }, { cwd = ctx.build_dir, log = ctx.log })
        return {
            includes = { util.join(ctx.prefix, "include") },
            libdirs = { util.join(ctx.prefix, "lib") },
            libs = { "cpp_lib" },
        }
    end,
}
LUA

# Project A: standard libstdc++ + cxx11_abi=1 + custom option TAG_VAL=100
cat > "$TEST_ROOT/proj-a/gcpkg.yaml" <<'YAML'
schema: 1
project: proj-a
abi:
  libc: glibc
  cxx_stdlib: libstdc++
  cxx11_abi: 1
dependencies:
  - cpp-lib
options:
  cpp-lib:
    defines:
      TAG_VAL: "100"
YAML

# Project B: libstdc++ + cxx11_abi=0 (different ABI!) + default TAG_VAL=7
cat > "$TEST_ROOT/proj-b/gcpkg.yaml" <<'YAML'
schema: 1
project: proj-b
abi:
  libc: glibc
  cxx_stdlib: libstdc++
  cxx11_abi: 0
dependencies:
  - cpp-lib
YAML

# Project C: libc++ (dual-stdlib coexistence! Must share pure-c-lib AND isolate cpp-lib!)
cat > "$TEST_ROOT/proj-c/gcpkg.yaml" <<'YAML'
schema: 1
project: proj-c
abi:
  libc: glibc
  cxx_stdlib: libc++
dependencies:
  - cpp-lib
YAML

"$GCPKG" install -C "$TEST_ROOT/proj-a" --ports "$TEST_ROOT/ports" --store "$TEST_ROOT/store"
"$GCPKG" install -C "$TEST_ROOT/proj-b" --ports "$TEST_ROOT/ports" --store "$TEST_ROOT/store"
"$GCPKG" install -C "$TEST_ROOT/proj-c" --ports "$TEST_ROOT/ports" --store "$TEST_ROOT/store"

# Verify 3-way coexistence (libstdc++ cxx11=1 custom, libstdc++ cxx11=0, libc++) + pure-C dedup + schema-2 lockfile!
python3 - "$TEST_ROOT" <<'PY'
import json, os, sys
root = sys.argv[1]
la = json.load(open(f"{root}/proj-a/gcpkg.lock"))
lb = json.load(open(f"{root}/proj-b/gcpkg.lock"))
lc = json.load(open(f"{root}/proj-c/gcpkg.lock"))
assert la["schema"] == 2 and lb["schema"] == 2 and lc["schema"] == 2, "expected lockfile schema 2"
ra = {r["name"]: r for r in la["resolved"]}
rb = {r["name"]: r for r in lb["resolved"]}
rc = {r["name"]: r for r in lc["resolved"]}
print("proj-a slots:", {k: v["key"] for k, v in ra.items()})
print("proj-b slots:", {k: v["key"] for k, v in rb.items()})
print("proj-c slots:", {k: v["key"] for k, v in rc.items()})
assert len({ra["cpp-lib"]["key"], rb["cpp-lib"]["key"], rc["cpp-lib"]["key"]}) == 3, "all 3 cpp-lib variants MUST coexist!"
assert ra["pure-c-lib"]["key"] == rb["pure-c-lib"]["key"] == rc["pure-c-lib"]["key"], \
    "pure-c-lib (abi_surface=c) MUST deduplicate across libstdc++(cxx11=1), libstdc++(cxx11=0), and libc++!"
assert len({la["closure_hash"], lb["closure_hash"], lc["closure_hash"]}) == 3, "project closure hashes must differ!"
for key in (ra["cpp-lib"]["key"], rb["cpp-lib"]["key"], rc["cpp-lib"]["key"]):
    assert os.path.isfile(f"{root}/store/manifest/{key}.json"), f"missing manifest {key}"
mc = json.load(open(f"{root}/store/manifest/{rc['cpp-lib']['key']}.json"))
print("proj-c cpp-lib archive cxx_runtimes:", mc.get("elf_audit", {}).get("cxx_runtimes"))
assert "libc++" in mc.get("elf_audit", {}).get("cxx_runtimes", []), "expected libc++ detected in static archive!"
print("COEXISTENCE_3WAY_DUAL_STDLIB_AND_C_DEDUP_VERIFIED")
PY

# Verify --frozen-lockfile passes on matching lock, fails on drifted lock!
"$GCPKG" install -C "$TEST_ROOT/proj-a" --ports "$TEST_ROOT/ports" --store "$TEST_ROOT/store" --frozen-lockfile
echo "FROZEN_LOCKFILE_PASS_OK"

# Tamper lockfile slot key and confirm --frozen-lockfile catches drift!
sed -i 's/cpp-lib-1.0.0/cpp-lib-1.0.0-tampered/g' "$TEST_ROOT/proj-a/gcpkg.lock"
if "$GCPKG" install -C "$TEST_ROOT/proj-a" --ports "$TEST_ROOT/ports" --store "$TEST_ROOT/store" --frozen-lockfile >/dev/null 2>&1; then
    echo "ERROR: --frozen-lockfile should have failed on tampered lock!"
    exit 1
fi
echo "FROZEN_LOCKFILE_DRIFT_CAUGHT_OK"

# Verify gcpkg migrate --plan on the test store
"$GCPKG" migrate --plan "$TEST_ROOT/store" /mnt/other/store

# Verify gcpkg audit on proj-b
"$GCPKG" audit "$TEST_ROOT/proj-b" --ports "$TEST_ROOT/ports" --store "$TEST_ROOT/store"

# ---------------------------------------------------------------------------
# 6. Live Clang vs GCC ABI Governance:
#    - gcc-only port defaults to `.so` shared library and links cleanly into
#      Clang projects (including libc++ when abi_surface="c") alongside Clang `.a`
#    - forcing `[static]` on a gcc-only port alongside a Clang static `.a` in
#      EITHER a project OR another port MUST fail with `E_COMPILER_STATIC_MIX`
#    - gcc-only C++ port under `libc++` MUST fail with `E_STDLIB_UNSUPPORTED`
# ---------------------------------------------------------------------------
if command -v gcc >/dev/null 2>&1; then
    echo "=== [6] Clang-first + GCC-only shared-default & E_COMPILER_STATIC_MIX ==="
    mkdir -p "$TEST_ROOT/ports/gcc-only-c" "$TEST_ROOT/ports/gcc-only-cxx" "$TEST_ROOT/ports/clang-consumer-port" \
             "$TEST_ROOT/proj-gcc-ok" "$TEST_ROOT/proj-gcc-static-bad" "$TEST_ROOT/proj-gcc-cxx-libcxx-bad"

    cat > "$TEST_ROOT/ports/gcc-only-c/features.yaml" <<'YAML'
schema: 1
port: gcc-only-c
abi_surface: c
compiler_policy: gcc-only
features:
  static:
    default: true
    description: Build static archive
    args: []
    conflicts: ["shared"]
  shared:
    default: false
    description: Build shared library
    args: []
    conflicts: ["static"]
YAML

    cat > "$TEST_ROOT/ports/gcc-only-c/build.lua" <<'LUA'
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return {
    name = "gcc-only-c",
    version = "1.0.0",
    abi_surface = "c",
    compiler_policy = "gcc-only",
    dependencies = {},
    build = function(ctx)
        fs.mkdirs(util.join(ctx.prefix, "include"))
        fs.mkdirs(util.join(ctx.prefix, "lib"))
        fs.write(util.join(ctx.prefix, "include", "gcc_only_c.h"), "int gcc_only_add(int a, int b);\n")
        local cpath = util.join(ctx.build_dir, "gcc_only_c.c")
        fs.write(cpath, '#include "gcc_only_c.h"\nint gcc_only_add(int a, int b) { return a + b; }\n')
        local obj = util.join(ctx.build_dir, "gcc_only_c.o")
        ctx.exec({ ctx.compiler.wrapper_cc, "-O2", "-fPIC", "-I" .. util.join(ctx.prefix, "include"), "-c", cpath, "-o", obj }, { cwd = ctx.build_dir, log = ctx.log })
        local isStatic = ctx.features and ctx.features.enabled and ctx.features.enabled["static"] and not ctx.features.enabled["shared"]
        if isStatic then
            ctx.exec({ "ar", "rcs", util.join(ctx.prefix, "lib", "libgcc_only_c.a"), obj }, { cwd = ctx.build_dir, log = ctx.log })
        else
            ctx.exec({ ctx.compiler.wrapper_cc, "-shared", "-Wl,-soname,libgcc_only_c.so", obj, "-o", util.join(ctx.prefix, "lib", "libgcc_only_c.so") }, { cwd = ctx.build_dir, log = ctx.log })
        end
        return {
            includes = { util.join(ctx.prefix, "include") },
            libdirs = { util.join(ctx.prefix, "lib") },
            libs = { "gcc_only_c" },
        }
    end,
}
LUA

    cat > "$TEST_ROOT/ports/gcc-only-cxx/features.yaml" <<'YAML'
schema: 1
port: gcc-only-cxx
abi_surface: cxx
compiler_policy: gcc-only
features:
  shared:
    default: true
    args: []
YAML
    cat > "$TEST_ROOT/ports/gcc-only-cxx/build.lua" <<'LUA'
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
return {
    name = "gcc-only-cxx",
    version = "1.0.0",
    abi_surface = "cxx",
    compiler_policy = "gcc-only",
    dependencies = {},
    build = function(ctx)
        fs.mkdirs(util.join(ctx.prefix, "include"))
        fs.mkdirs(util.join(ctx.prefix, "lib"))
        return { includes = { util.join(ctx.prefix, "include") }, libdirs = { util.join(ctx.prefix, "lib") }, libs = {} }
    end,
}
LUA

    # Port that links gcc-only-c[static] + pure-c-lib (clang static) -> MUST fail Gate 1 BEFORE building!
    cat > "$TEST_ROOT/ports/clang-consumer-port/build.lua" <<'LUA'
return {
    name = "clang-consumer-port",
    version = "1.0.0",
    abi_surface = "c",
    dependencies = { "pure-c-lib", "gcc-only-c[static]" },
    build = function(ctx)
        error("SHOULD_NOT_REACH_BUILD_WITH_MIXED_STATIC_COMPILERS")
    end,
}
LUA

    # 6a. Project linking default gcc-only-c (auto-defaults to shared `.so`!) + cpp-lib (Clang libc++ static `.a`) -> MUST PASS & RUN!
    cat > "$TEST_ROOT/proj-gcc-ok/gcpkg.yaml" <<'YAML'
schema: 1
project: proj-gcc-ok
abi:
  libc: glibc
  cxx_stdlib: libc++
dependencies:
  - gcc-only-c
  - cpp-lib
YAML
    cat > "$TEST_ROOT/proj-gcc-ok/main.cpp" <<'CPP'
#include <iostream>
#include <cpp_lib.hpp>
extern "C" {
#include <gcc_only_c.h>
}
int main() {
    std::cout << "mixed_ok:" << cpp_tag() << ":" << gcc_only_add(19, 23) << "\n";
    return 0;
}
CPP
    cat > "$TEST_ROOT/proj-gcc-ok/gcpkg.lua" <<'LUA'
local cc = require("gcpkg.build.cc")
local util = require("gcpkg.util")
return {
    name = "proj-gcc-ok",
    build = function(ctx)
        return cc.executable {
            sources = { util.join(ctx.project_dir, "main.cpp") },
            includes = ctx.includes,
            libdirs = ctx.libdirs,
            libs = ctx.libs,
            link_flags = ctx.link_flags,
            flags = { "-std=c++17" },
            cwd = ctx.project_dir,
            outdir = util.join(ctx.build_dir, "obj"),
            compiler = ctx.compiler.wrapper_cxx,
            cxx = true,
            exec = ctx.exec, record = ctx.record, log = ctx.log,
            output = util.join(ctx.build_dir, "proj-gcc-ok"),
        }
    end,
}
LUA
    "$GCPKG" build -C "$TEST_ROOT/proj-gcc-ok" --ports "$TEST_ROOT/ports" --store "$TEST_ROOT/store"
    OUT_OK=$("$TEST_ROOT/proj-gcc-ok/.gcpkg/build/proj-gcc-ok")
    echo "proj-gcc-ok output: $OUT_OK"
    [ "$OUT_OK" = "mixed_ok:49:42" ]

    # Verify manifest recorded compiler_family=gcc, linkage=shared, and real `.comment` detected gcc!
    python3 - "$TEST_ROOT" <<'PY'
import glob, json, sys
root = sys.argv[1]
mfs = glob.glob(f"{root}/store/manifest/gcc-only-c-1.0.0*.json")
assert len(mfs) == 1, f"expected 1 gcc-only-c manifest, got {mfs}"
m = json.load(open(mfs[0]))
assert m["compiler_policy"] == "gcc-only", m
assert m["compiler_family"] == "gcc", m
assert m["linkage"] == "shared", m
assert m["elf_audit"]["has_shared_libs"] is True, m["elf_audit"]
assert "gcc" in m["elf_audit"]["compilers"], m["elf_audit"]
print("GCC_ONLY_SHARED_DEFAULT_AND_COMMENT_AUDIT_OK")
PY

    # 6b. Project forcing gcc-only-c[static] alongside Clang static pure-c-lib -> MUST FAIL with E_COMPILER_STATIC_MIX!
    cat > "$TEST_ROOT/proj-gcc-static-bad/gcpkg.yaml" <<'YAML'
schema: 1
project: proj-gcc-static-bad
dependencies:
  - gcc-only-c[static]
  - pure-c-lib
YAML
    set +e
    BAD_PROJ_OUT=$("$GCPKG" install -C "$TEST_ROOT/proj-gcc-static-bad" --ports "$TEST_ROOT/ports" --store "$TEST_ROOT/store" 2>&1)
    BAD_PROJ_RC=$?
    set -e
    echo "$BAD_PROJ_OUT" | grep -q "E_COMPILER_STATIC_MIX" || { echo "Missing E_COMPILER_STATIC_MIX in project error:"; echo "$BAD_PROJ_OUT"; exit 1; }
    [ "$BAD_PROJ_RC" -ne 0 ]
    echo "PROJECT_COMPILER_STATIC_MIX_CAUGHT_OK"

    # 6c. Port linking gcc-only-c[static] alongside Clang static pure-c-lib -> MUST FAIL with E_COMPILER_STATIC_MIX BEFORE port build!
    set +e
    BAD_PORT_OUT=$("$GCPKG" install clang-consumer-port --ports "$TEST_ROOT/ports" --store "$TEST_ROOT/store" 2>&1)
    BAD_PORT_RC=$?
    set -e
    echo "$BAD_PORT_OUT" | grep -q "E_COMPILER_STATIC_MIX" || { echo "Missing E_COMPILER_STATIC_MIX in port error:"; echo "$BAD_PORT_OUT"; exit 1; }
    echo "$BAD_PORT_OUT" | grep -qv "SHOULD_NOT_REACH_BUILD_WITH_MIXED_STATIC_COMPILERS"
    [ "$BAD_PORT_RC" -ne 0 ]
    echo "PORT_COMPILER_STATIC_MIX_CAUGHT_OK"

    # 6d. gcc-only C++ port under libc++ project -> MUST FAIL with E_STDLIB_UNSUPPORTED!
    cat > "$TEST_ROOT/proj-gcc-cxx-libcxx-bad/gcpkg.yaml" <<'YAML'
schema: 1
project: proj-gcc-cxx-libcxx-bad
abi:
  libc: glibc
  cxx_stdlib: libc++
dependencies:
  - gcc-only-cxx
YAML
    set +e
    BAD_CXX_OUT=$("$GCPKG" install -C "$TEST_ROOT/proj-gcc-cxx-libcxx-bad" --ports "$TEST_ROOT/ports" --store "$TEST_ROOT/store" 2>&1)
    BAD_CXX_RC=$?
    set -e
    echo "$BAD_CXX_OUT" | grep -q "E_STDLIB_UNSUPPORTED" || { echo "Missing E_STDLIB_UNSUPPORTED:"; echo "$BAD_CXX_OUT"; exit 1; }
    [ "$BAD_CXX_RC" -ne 0 ]
    echo "GCC_ONLY_CXX_LIBCXX_REJECTED_OK"
fi

rm -rf "$TEST_ROOT"
echo "ABI_MIGRATION_COMPAT_ALL_PASSED"
