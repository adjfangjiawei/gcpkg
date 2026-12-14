-- Thin Assembly Port for `ports/lz4/liblz4`
-- Merges pre-built block + hc + frame + file atoms with ZERO C recompilation and ZERO vendored xxhash!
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
        local isShared = ctx.active_features and ctx.active_features.shared == true

        local hdrDep = assert(ctx.dep("ports/lz4/headers"), "missing ports/lz4/headers")
        local hdrInc = (hdrDep.includes and hdrDep.includes[1]) or util.join(hdrDep.prefix, "include")
        local xxhDep = assert(ctx.dep("ports/xxhash--cyan4973/xxh32"), "missing ports/xxhash--cyan4973/xxh32")
        local xxhLib = assert(atomic.find_dep_lib(xxhDep, { "xxh32" }), "missing libxxh32")

        local archives = {}
        for _, sp in ipairs({
            { id = "ports/lz4/block", lib = "lz4_block" },
            { id = "ports/lz4/hc",    lib = "lz4_hc" },
            { id = "ports/lz4/frame", lib = "lz4_frame" },
            { id = "ports/lz4/file",  lib = "lz4_file" },
        }) do
            local d = assert(ctx.dep(sp.id), "missing atomic dependency " .. sp.id)
            local arc = assert(atomic.find_dep_lib(d, { sp.lib }, { static_only = true }),
                "missing static archive for " .. sp.id)
            archives[#archives + 1] = arc
        end

        local verInfo = atomic.parse_semver(ctx.version) or { version = ctx.version, major = 1 }
        atomic.assemble_library(ctx, {
            lib_name = "lz4",
            atom_archives = archives,
            shared = isShared,
            version = verInfo.version,
            soversion = tostring(verInfo.major or 1),
            languages = "C",
            link_libs = { xxhLib },
            dep_keys = { xxhDep.key },
            cmake_defines = (isShared and prof.os == "windows") and { CMAKE_WINDOWS_EXPORT_ALL_SYMBOLS = "ON" } or nil,
        })

        return common.export_lib_metadata(ctx, atomic, prof, {
            lib_name = "lz4",
            cmake_package = "lz4",
            cmake_target = "LZ4::lz4",
            cmake_alias = isShared and "LZ4::lz4_shared" or "LZ4::lz4_static",
            pc_name = "liblz4",
            pc_description = "Extremely fast lossless compression algorithm library (thin-assembled)",
            pc_requires = { "liblz4-headers" },
            pc_requires_private = { "libxxh32" },
            version = verInfo.version,
            soversion = tostring(verInfo.major or 1),
            shared = isShared,
            hdr_inc = hdrInc,
            find_deps = {
                { package = "lz4Headers", key = hdrDep.key, target = "LZ4::headers" },
                { package = "xxh32",      key = xxhDep.key, target = "xxHash::xxh32" },
            },
            link_libraries = { "LZ4::headers", "xxHash::xxh32" },
        })
    end,
}
