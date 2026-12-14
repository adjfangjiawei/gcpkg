-- Unified Lightweight Atomic Build Engine for `ports/7zip--ip7zip/*` (Redline 6 / §7.0.4 / §7.3).
-- ZERO `Bundles/Alone2/makefile.gcc`, ZERO `c-core` junk drawer, ZERO vendored `C/Blake2s.c` or `C/Xxh64.c`!
-- Architecture:
--   L0 `config`               : platform macros header + normalized C/CPP headers (patches `C/Blake2.h` & `C/Xxh64.h`
--                               to wrap owning `ports/libb2--blake2` & `ports/xxhash--cyan4973`)
--   L1 `c-{crc,sha256,sha1,aes,lz,lzma,lzma2,ppmd,bcj,delta,threads}` : 11 per-C-algorithm static atoms
--   L2 `cpp-common`, `cpp-7zip-common` : C++ base & archive common atoms
--   L3 `codec-{lzma,deflate,bzip2,ppmd,bcj,crypto}` : 6 codec atoms (`codec-crypto` bridges BLAKE2s/sp -> libb2 & XXH64 -> xxhash)
--   L4 `archive-{7z,zip,tar,gzip,bzip2,xz,rar,cab,iso,wim,udf,elf,pe,dmg,nsis,rpm,deb,cpio,ar,split}` : 20 per-format atoms
--   L5 `cli`                  : UI/Common + UI/Console linking enabled atoms with whole-archive registration -> `7zz` / `7z`
--   Root `ports/7zip--ip7zip` : Stage-0 external/OS channels or Stage-2 zero-rebuild umbrella forwarding `cli`
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local M = {}

local FORBIDDEN_VENDORED = {
    ["C/Blake2s.c"] = "ports/libb2--blake2/{blake2s,blake2sp}",
    ["C/Xxh64.c"]   = "ports/xxhash--cyan4973/xxh64",
}

local function resolve_source_inputs(ctx)
    if ctx.mode ~= "source" then return nil end
    return ctx.use("plugins/recipe").resolve_inputs(ctx)
end

local function load_defines(ctx, prof)
    local pmPath = util.join(ctx.port_dir, "..", "platform_macros.yaml")
    local pmRaw = yaml.parse(assert(ctx.fs.read(pmPath), "7zip/_common: missing platform_macros.yaml")) or {}
    local macros = ctx.use("plugins/recipe").atomic.resolve_platform_macros(pmRaw.macros or {}, prof)
    local defs = {}
    local keys = {}
    for k in pairs(macros) do keys[#keys + 1] = k end
    table.sort(keys)
    for _, k in ipairs(keys) do
        local v = macros[k]
        if v == true then
            defs[#defs + 1] = k
        elseif v ~= false and v ~= nil then
            defs[#defs + 1] = k .. "=" .. tostring(v)
        end
    end
    return defs
end

local function check_not_vendored(rel)
    local norm = rel:gsub("\\", "/")
    local owner = FORBIDDEN_VENDORED[norm]
    if owner then
        error(string.format("E_VENDORED_THIRD_PARTY_FORBIDDEN: 7zip must NEVER compile %s; link owning %s", norm, owner))
    end
end

local function whole_archive_wrap(prof, archives)
    local out = {}
    if #archives == 0 then return out end
    if prof.os == "macos" or prof.os == "darwin" then
        for _, a in ipairs(archives) do
            out[#out + 1] = "-Wl,-force_load," .. tostring(a):gsub("\\", "/")
        end
    elseif prof.os == "windows" then
        for _, a in ipairs(archives) do
            out[#out + 1] = "/WHOLEARCHIVE:" .. tostring(a):gsub("\\", "/")
        end
    else
        out[#out + 1] = "-Wl,--whole-archive"
        for _, a in ipairs(archives) do out[#out + 1] = a end
        out[#out + 1] = "-Wl,--no-whole-archive"
    end
    return out
end

-- Bridge C files eliminating vendored C/Blake2s.c and C/Xxh64.c in favor of owning ports/libb2--blake2 and ports/xxhash--cyan4973
M.BLAKE2S_BRIDGE_C = [[
/* gcpkg bridge: routes 7-Zip Blake2sp API strictly to owning ports/libb2--blake2/{blake2s,blake2sp} */
#include <stddef.h>
#include <stdint.h>
#include <string.h>
#include <blake2.h>
#include "Blake2.h"

void Z7_FASTCALL Blake2sp_Prepare(void) {}

void Blake2sp_Init(CBlake2sp *p) {
    blake2sp_init(&p->gcpkg_b2sp, Z7_BLAKE2S_DIGEST_SIZE);
}

void Blake2sp_InitState(CBlake2sp *p) {
    blake2sp_init(&p->gcpkg_b2sp, Z7_BLAKE2S_DIGEST_SIZE);
}

void Blake2sp_Update(CBlake2sp *p, const Byte *data, size_t size) {
    if (size > 0) {
        blake2sp_update(&p->gcpkg_b2sp, data, size);
    }
}

void Blake2sp_Final(CBlake2sp *p, Byte *digest) {
    blake2sp_final(&p->gcpkg_b2sp, digest, Z7_BLAKE2S_DIGEST_SIZE);
}
]]

M.XXH64_BRIDGE_C = [[
/* gcpkg bridge: routes 7-Zip Xxh64 API strictly to owning ports/xxhash--cyan4973/xxh64 */
#include <stddef.h>
#include <stdint.h>
#include <xxhash.h>
#include "Xxh64.h"

void Xxh64State_Init(CXxh64State *p) {
    XXH64_reset(&p->gcpkg_xxh64, 0);
}

void Xxh64State_UpdateBlocks(CXxh64State *p, const void *data, const void *end) {
    if (end > data) {
        XXH64_update(&p->gcpkg_xxh64, data, (size_t)((const char *)end - (const char *)data));
    }
}

UInt64 Xxh64State_Digest(const CXxh64State *p, UInt64 len, const void *data, size_t rem) {
    XXH64_state_t tmp;
    (void)len;
    XXH64_copyState(&tmp, &p->gcpkg_xxh64);
    if (rem > 0 && data) {
        XXH64_update(&tmp, data, rem);
    }
    return (UInt64)XXH64_digest(&tmp);
}
]]

function M.config()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "24.09")
            atomic.check_version_range(ctx.name, ver, "21.0.0", "31.99.99")

            local b2Hdr = assert(ctx.dep("ports/libb2--blake2/headers"), "missing ports/libb2--blake2/headers")
            local xxhHdr = assert(ctx.dep("ports/xxhash--cyan4973/headers"), "missing ports/xxhash--cyan4973/headers")
            local srcDir = recipe.acquire_source(ctx)
            local privDir = util.join(ctx.prefix, "share", "7zip-internal")
            local cDir = util.join(privDir, "C")
            local cppDir = util.join(privDir, "CPP")
            fs.mkdirs(cDir)
            fs.mkdirs(cppDir)
            fs.mkdirs(util.join(ctx.prefix, "include"))

            -- Copy C and CPP header trees into immutable private prefix
            for _, sub in ipairs({ { src = util.join(srcDir, "C"), dst = cDir }, { src = util.join(srcDir, "CPP"), dst = cppDir } }) do
                for _, rel in ipairs(fs.walk_files(sub.src) or {}) do
                    local norm = rel:gsub("\\", "/")
                    if norm:match("%.h$") then
                        local dstF = util.join(sub.dst, norm)
                        fs.mkdirs(util.dirname(dstF))
                        fs.copy(util.join(sub.src, norm), dstF)
                    end
                end
            end

            -- Patch C/Blake2.h in isolated prefix so CBlake2sp wraps owning libb2 blake2sp_state (§7.0.4)
            local blake2Hdr = util.join(srcDir, "C", "Blake2.h")
            if fs.isfile(blake2Hdr) then
                atomic.patch_file_anchors(blake2Hdr, util.join(cDir, "Blake2.h"), {
                    {
                        desc = "replace vendored CBlake2sp definition with owning libb2 blake2sp_state wrapper",
                        find = '#include "7zTypes.h"',
                        replace = '#include "7zTypes.h"\n#include <blake2.h>',
                        min_matches = 1,
                        max_matches = 1,
                    },
                    {
                        desc = "embed blake2sp_state field inside CBlake2sp",
                        find = "typedef struct\n{",
                        replace = "typedef struct\n{\n  blake2sp_state gcpkg_b2sp;",
                        min_matches = 1,
                        max_matches = 2,
                    },
                }, { port = "ports/7zip--ip7zip/config" })
            end

            -- Patch C/Xxh64.h in isolated prefix so CXxh64State wraps owning xxhash XXH64_state_t (§7.0.4)
            local xxh64Hdr = util.join(srcDir, "C", "Xxh64.h")
            if fs.isfile(xxh64Hdr) then
                atomic.patch_file_anchors(xxh64Hdr, util.join(cDir, "Xxh64.h"), {
                    {
                        desc = "include owning xxhash.h in C/Xxh64.h",
                        find = '#include "7zTypes.h"',
                        replace = '#include "7zTypes.h"\n#include <xxhash.h>',
                        min_matches = 1,
                        max_matches = 1,
                    },
                    {
                        desc = "embed XXH64_state_t inside CXxh64State",
                        find = "typedef struct\n{",
                        replace = "typedef struct\n{\n  XXH64_state_t gcpkg_xxh64;",
                        min_matches = 1,
                        max_matches = 2,
                    },
                }, { port = "ports/7zip--ip7zip/config" })
            end

            local b2Inc = (b2Hdr.includes and b2Hdr.includes[1]) or util.join(b2Hdr.prefix, "include")
            local xxhInc = (xxhHdr.includes and xxhHdr.includes[1]) or util.join(xxhHdr.prefix, "include")

            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = "sevenzip_config",
                target = "SevenZip::config",
                version = ver,
                kind = "INTERFACE",
                artifact_key = ctx.key,
            })
            return {
                includes = { privDir, cDir, cppDir, b2Inc, xxhInc },
                libdirs = {},
                libs = {},
                cmake_package = "sevenzip_config",
                cmake_target = "SevenZip::config",
            }
        end,
    }
end

function M.atom_lib(spec)
    assert(type(spec) == "table" and spec.atom_name and spec.lib_name, "7zip/_common: invalid atom_lib spec")
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "24.09")
            atomic.check_version_range(ctx.name, ver, "21.0.0", "31.99.99")

            local cfgDep = assert(ctx.dep("ports/7zip--ip7zip/config"), "missing ports/7zip--ip7zip/config")
            local srcDir = recipe.acquire_source(ctx)
            local privDir = util.join(cfgDep.prefix, "share", "7zip-internal")
            local cPriv = util.join(privDir, "C")
            local cppPriv = util.join(privDir, "CPP")

            local sources = {}
            local patchByRel = {}
            for _, ps in ipairs(spec.patch_sources or {}) do
                patchByRel[ps.rel] = ps
            end

            local function add_rel(rel, required)
                check_not_vendored(rel)
                local p = util.join(srcDir, rel)
                if not fs.isfile(p) then
                    if required then
                        error("7zip/" .. spec.atom_name .. ": missing required source " .. rel)
                    end
                    return
                end
                if patchByRel[rel] then
                    local dstP = util.join(ctx.build_dir, "patched_src", rel)
                    atomic.patch_file_anchors(p, dstP, patchByRel[rel].rules, {
                        port = "ports/7zip--ip7zip/" .. spec.atom_name,
                    })
                    sources[#sources + 1] = dstP
                else
                    sources[#sources + 1] = p
                end
            end

            for _, rel in ipairs(spec.sources or {}) do add_rel(rel, true) end
            for _, rel in ipairs(spec.optional_sources or {}) do add_rel(rel, false) end
            if type(spec.collect_sources) == "function" then
                for _, rel in ipairs(spec.collect_sources(fs, srcDir, prof) or {}) do
                    add_rel(rel, true)
                end
            end
            for _, gen in ipairs(spec.generated_sources or {}) do
                local gp = util.join(ctx.build_dir, "gen_src", gen.name)
                fs.mkdirs(util.dirname(gp))
                fs.write(gp, gen.content)
                sources[#sources + 1] = gp
            end
            assert(#sources > 0, "7zip/" .. spec.atom_name .. ": resolved 0 source files")

            local incDirs = { cPriv, cppPriv, privDir }
            for _, idir in ipairs(cfgDep.includes or {}) do incDirs[#incDirs + 1] = idir end
            for _, sub in ipairs(spec.extra_src_includes or {}) do
                incDirs[#incDirs + 1] = util.join(srcDir, sub)
            end

            local defs = load_defines(ctx, prof)
            for _, d in ipairs(spec.defines or {}) do defs[#defs + 1] = d end

            local linkLibs, depKeys = {}, {}
            for _, depSpec in ipairs(spec.link_deps or {}) do
                local d = assert(ctx.dep(depSpec.id), "7zip/" .. spec.atom_name .. ": missing dep " .. depSpec.id)
                if depSpec.include ~= false then
                    for _, idir in ipairs(d.includes or {}) do incDirs[#incDirs + 1] = idir end
                end
                if depSpec.lib then
                    local lp = assert(atomic.find_dep_lib(d, { depSpec.lib }),
                        "7zip/" .. spec.atom_name .. ": missing lib " .. depSpec.lib .. " in " .. depSpec.id)
                    linkLibs[#linkLibs + 1] = lp
                    if d.key then depKeys[#depKeys + 1] = d.key end
                end
            end

            local cflags = {}
            if prof.os ~= "windows" then
                cflags[#cflags + 1] = "-fno-strict-aliasing"
            end
            for _, f in ipairs(spec.cflags or {}) do cflags[#cflags + 1] = f end

            fs.mkdirs(util.join(ctx.prefix, "include"))
            atomic.build_atomic_lib(ctx, {
                lib_name = spec.lib_name,
                version = ver,
                shared = false,
                languages = spec.languages or "C",
                sources = sources,
                include_dirs = incDirs,
                defines = defs,
                cflags = cflags,
                link_libs = linkLibs,
                dep_keys = depKeys,
            })

            local names = atomic.shared_lib_names(spec.lib_name, ver, "0", prof.os)
            local pkgName = "sevenzip_" .. spec.atom_name:gsub("[^%w_]", "_")
            local tgtName = "SevenZip::" .. spec.atom_name:gsub("[^%w_]", "_")
            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = pkgName,
                target = tgtName,
                version = ver,
                kind = "STATIC",
                location = "lib/" .. names.static,
                artifact_key = ctx.key,
            })
            return {
                linkage = "static",
                includes = { cPriv, cppPriv },
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { spec.lib_name },
                cmake_package = pkgName,
                cmake_target = tgtName,
            }
        end,
    }
end

M.ARCHIVE_FORMATS = {
    "7z", "zip", "tar", "gzip", "bzip2", "xz", "rar", "cab", "iso", "wim",
    "udf", "elf", "pe", "dmg", "nsis", "rpm", "deb", "cpio", "ar", "split",
}

M.CODEC_ATOMS = {
    { id = "ports/7zip--ip7zip/codec-lzma",    lib = "7z_codec_lzma" },
    { id = "ports/7zip--ip7zip/codec-deflate", lib = "7z_codec_deflate" },
    { id = "ports/7zip--ip7zip/codec-bzip2",   lib = "7z_codec_bzip2" },
    { id = "ports/7zip--ip7zip/codec-ppmd",    lib = "7z_codec_ppmd" },
    { id = "ports/7zip--ip7zip/codec-bcj",     lib = "7z_codec_bcj" },
    { id = "ports/7zip--ip7zip/codec-crypto",  lib = "7z_codec_crypto" },
}

M.C_ATOMS = {
    { id = "ports/7zip--ip7zip/c-crc",     lib = "7z_c_crc" },
    { id = "ports/7zip--ip7zip/c-sha256",  lib = "7z_c_sha256" },
    { id = "ports/7zip--ip7zip/c-sha1",    lib = "7z_c_sha1" },
    { id = "ports/7zip--ip7zip/c-aes",     lib = "7z_c_aes" },
    { id = "ports/7zip--ip7zip/c-lz",      lib = "7z_c_lz" },
    { id = "ports/7zip--ip7zip/c-lzma",    lib = "7z_c_lzma" },
    { id = "ports/7zip--ip7zip/c-lzma2",   lib = "7z_c_lzma2" },
    { id = "ports/7zip--ip7zip/c-ppmd",    lib = "7z_c_ppmd" },
    { id = "ports/7zip--ip7zip/c-bcj",     lib = "7z_c_bcj" },
    { id = "ports/7zip--ip7zip/c-delta",   lib = "7z_c_delta" },
    { id = "ports/7zip--ip7zip/c-threads", lib = "7z_c_threads" },
}

function M.cli()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "24.09")
            atomic.check_version_range(ctx.name, ver, "21.0.0", "31.99.99")

            local cfgDep = assert(ctx.dep("ports/7zip--ip7zip/config"), "missing ports/7zip--ip7zip/config")
            local cppCommonDep = assert(ctx.dep("ports/7zip--ip7zip/cpp-common"), "missing ports/7zip--ip7zip/cpp-common")
            local cpp7zDep = assert(ctx.dep("ports/7zip--ip7zip/cpp-7zip-common"), "missing ports/7zip--ip7zip/cpp-7zip-common")
            local srcDir = recipe.acquire_source(ctx)
            local privDir = util.join(cfgDep.prefix, "share", "7zip-internal")
            local cPriv = util.join(privDir, "C")
            local cppPriv = util.join(privDir, "CPP")

            local uiSources = {}
            local uiExclude = {
                ["WorkDir.cpp"] = false,
            }
            for _, relDir in ipairs({ "CPP/7zip/UI/Common", "CPP/7zip/UI/Console" }) do
                local full = util.join(srcDir, relDir)
                for _, rel in ipairs(fs.walk_files(full) or {}) do
                    local norm = rel:gsub("\\", "/")
                    if norm:match("%.cpp$") and not norm:find("/") then
                        if not norm:match("GUI") and not norm:match("^Bench") and not uiExclude[norm] then
                            uiSources[#uiSources + 1] = util.join(full, norm)
                        end
                    end
                end
            end
            table.sort(uiSources)
            assert(#uiSources > 0, "7zip/cli: resolved 0 UI/Common + UI/Console .cpp files")

            -- Collect enabled archive format atoms & codec atoms (whole-archive so REGISTER_ARC_*/REGISTER_CODEC_* run!)
            local wholeArchives = {}
            local af = ctx.active_features or {}
            for _, fmt in ipairs(M.ARCHIVE_FORMATS) do
                if af[fmt] then
                    local depId = "ports/7zip--ip7zip/archive-" .. fmt
                    local d = assert(ctx.dep(depId), "7zip/cli: missing enabled format atom " .. depId)
                    local libName = "7z_arc_" .. fmt:gsub("[^%w_]", "_")
                    wholeArchives[#wholeArchives + 1] = assert(
                        atomic.find_dep_lib(d, { libName }, { static_only = true }),
                        "7zip/cli: missing archive lib " .. libName
                    )
                end
            end
            for _, cd in ipairs(M.CODEC_ATOMS) do
                local d = ctx.dep(cd.id)
                if d then
                    wholeArchives[#wholeArchives + 1] = assert(
                        atomic.find_dep_lib(d, { cd.lib }, { static_only = true }),
                        "7zip/cli: missing codec lib " .. cd.lib
                    )
                end
            end

            local linkLibs = whole_archive_wrap(prof, wholeArchives)
            -- Link C++ common, C atoms, and owning external third-party atoms (libb2 + xxhash)
            linkLibs[#linkLibs + 1] = assert(atomic.find_dep_lib(cpp7zDep, { "7z_cpp_7zip_common" }, { static_only = true }))
            linkLibs[#linkLibs + 1] = assert(atomic.find_dep_lib(cppCommonDep, { "7z_cpp_common" }, { static_only = true }))
            for _, ca in ipairs(M.C_ATOMS) do
                local d = ctx.dep(ca.id)
                if d then
                    linkLibs[#linkLibs + 1] = assert(atomic.find_dep_lib(d, { ca.lib }, { static_only = true }))
                end
            end

            local depKeys = {}
            for _, extSpec in ipairs({
                { id = "ports/libb2--blake2/blake2sp", lib = "blake2sp" },
                { id = "ports/libb2--blake2/blake2s",  lib = "blake2s" },
                { id = "ports/xxhash--cyan4973/xxh64", lib = "xxh64" },
            }) do
                local d = ctx.dep(extSpec.id)
                if d then
                    linkLibs[#linkLibs + 1] = assert(atomic.find_dep_lib(d, { extSpec.lib }))
                    if d.key then depKeys[#depKeys + 1] = d.key end
                end
            end

            if prof.posix and prof.os ~= "macos" then
                linkLibs[#linkLibs + 1] = "pthread"
                linkLibs[#linkLibs + 1] = "dl"
            end

            local incDirs = { cPriv, cppPriv, privDir, util.join(srcDir, "CPP", "7zip", "UI", "Common"), util.join(srcDir, "CPP", "7zip", "UI", "Console") }
            for _, idir in ipairs(cfgDep.includes or {}) do incDirs[#incDirs + 1] = idir end
            local defs = load_defines(ctx, prof)
            defs[#defs + 1] = "Z7_7ZIP_ASM=0"

            atomic.build_atomic_exe(ctx, {
                exe_name = "7zz",
                languages = "CXX",
                sources = uiSources,
                include_dirs = incDirs,
                defines = defs,
                cflags = (prof.os ~= "windows") and { "-fno-strict-aliasing" } or {},
                link_libs = linkLibs,
                dep_keys = depKeys,
            })

            local isWin = (prof.os == "windows")
            local ext = isWin and ".exe" or ""
            local binDir = util.join(ctx.prefix, "bin")
            local zzPath = util.join(binDir, "7zz" .. ext)
            local zPath = util.join(binDir, "7z" .. ext)
            if util.path_sep() == ":" then
                fs.symlink("7zz" .. ext, zPath)
            else
                fs.copy(zzPath, zPath)
            end
            return {
                binaries = { binDir },
                bin_map = { ["7zz"] = zzPath, ["7z"] = zPath },
                exports_link_artifacts = false,
            }
        end,
    }
end

return M
