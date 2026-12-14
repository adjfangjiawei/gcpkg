-- Thin Assembly Port for `ports/zstd--facebook/libzstd`
-- Merges pre-built zstd functional atoms with ZERO C recompilation and ZERO vendored xxhash!
local util = require("gcpkg.util")
local common = load_local("../_common.lua")

return {
    build = function(ctx)
        if ctx.mode and ctx.mode ~= "source" then
            if ctx.mode_def and type(ctx.mode_def.channel) == "table" and ctx.mode_def.channel.provider then
                local ch = ctx.use(ctx.mode_def.channel.provider)
                local installFn = ch.install or ch.install_pkg
                return installFn(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
            end
            error("E_CHANNEL_UNCONFIGURED: mode '" .. tostring(ctx.mode) .. "' has no declared channel.provider")
        end
        local recipe = ctx.use("plugins/recipe")
        local tc = ctx.use("plugins/toolchain/c-toolchain")
        local atomic = recipe.atomic
        local prof = tc.target_profile(ctx.target_facts)
        local af = ctx.active_features or {}
        local isShared = af.shared == true

        local hdrDep = assert(ctx.dep("ports/zstd--facebook/headers"), "missing ports/zstd--facebook/headers")
        local hdrInc = (hdrDep.includes and hdrDep.includes[1]) or util.join(hdrDep.prefix, "include")
        local xxhDep = assert(ctx.dep("ports/xxhash--cyan4973/xxh64"), "missing ports/xxhash--cyan4973/xxh64")
        local xxhLib = assert(atomic.find_dep_lib(xxhDep, { "xxh64" }), "missing libxxh64")

        local atomSpecs = {
            { id = "ports/zstd--facebook/common",        lib = "zstd_common" },
            { id = "ports/zstd--facebook/entropy",       lib = "zstd_entropy" },
            { id = "ports/zstd--facebook/compress-fast", lib = "zstd_compress_fast" },
            { id = "ports/zstd--facebook/compress-lazy", lib = "zstd_compress_lazy" },
            { id = "ports/zstd--facebook/compress-opt",  lib = "zstd_compress_opt" },
            { id = "ports/zstd--facebook/compress-core", lib = "zstd_compress_core" },
            { id = "ports/zstd--facebook/decompress",    lib = "zstd_decompress" },
            { id = "ports/zstd--facebook/dictbuilder",   lib = "zstd_dictbuilder" },
        }
        if af.multithread then
            atomSpecs[#atomSpecs + 1] = { id = "ports/zstd--facebook/compress-mt", lib = "zstd_compress_mt" }
        end
        if af.legacy then
            atomSpecs[#atomSpecs + 1] = { id = "ports/zstd--facebook/legacy", lib = "zstd_legacy" }
        end

        local archives = {}
        for _, sp in ipairs(atomSpecs) do
            local d = assert(ctx.dep(sp.id), "missing atomic dependency " .. sp.id)
            local arc = assert(atomic.find_dep_lib(d, { sp.lib }, { static_only = true }),
                "missing static archive for " .. sp.id)
            archives[#archives + 1] = arc
        end

        local linkLibs = { xxhLib }
        local pcLibsPriv = {}
        if af.multithread and prof.os ~= "windows" and prof.os ~= "macos" and prof.os ~= "darwin" then
            linkLibs[#linkLibs + 1] = "pthread"
            pcLibsPriv[#pcLibsPriv + 1] = "-pthread"
        end

        local verInfo = atomic.parse_semver(ctx.version) or { version = ctx.version, major = 1 }
        atomic.assemble_library(ctx, {
            lib_name = "zstd",
            atom_archives = archives,
            shared = isShared,
            version = verInfo.version,
            soversion = tostring(verInfo.major or 1),
            languages = "C",
            link_libs = linkLibs,
            dep_keys = { xxhDep.key },
            cmake_defines = (isShared and prof.os == "windows") and { CMAKE_WINDOWS_EXPORT_ALL_SYMBOLS = "ON" } or nil,
        })

        return common.export_lib_metadata(ctx, atomic, prof, {
            lib_name = "zstd",
            cmake_package = "zstd",
            cmake_target = "zstd::libzstd",
            cmake_alias = isShared and "zstd::libzstd_shared" or "zstd::libzstd_static",
            pc_name = "libzstd",
            pc_file = "libzstd",
            pc_description = "Fast lossless compression algorithm library (thin-assembled)",
            pc_requires = { "libzstd-headers" },
            pc_requires_private = { "libxxh64" },
            pc_libs_private = pcLibsPriv,
            version = verInfo.version,
            soversion = tostring(verInfo.major or 1),
            shared = isShared,
            hdr_inc = hdrInc,
            find_deps = {
                { package = "zstdHeaders", key = hdrDep.key, target = "zstd::headers" },
                { package = "xxh64",       key = xxhDep.key, target = "xxHash::xxh64" },
            },
            link_libraries = { "zstd::headers", "xxHash::xxh64" },
        })
    end,
}
