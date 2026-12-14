-- Thin Assembly Port for `ports/libb2--blake2/libb2`
-- Merges pre-built blake2s + blake2b + blake2sp + blake2bp atoms with ZERO C recompilation!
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

        local hdrDep = assert(ctx.dep("ports/libb2--blake2/headers"), "missing ports/libb2--blake2/headers")
        local hdrInc = (hdrDep.includes and hdrDep.includes[1]) or util.join(hdrDep.prefix, "include")

        local archives = {}
        for _, sp in ipairs({
            { id = "ports/libb2--blake2/blake2s",  lib = "blake2s" },
            { id = "ports/libb2--blake2/blake2b",  lib = "blake2b" },
            { id = "ports/libb2--blake2/blake2sp", lib = "blake2sp" },
            { id = "ports/libb2--blake2/blake2bp", lib = "blake2bp" },
        }) do
            local d = assert(ctx.dep(sp.id), "missing atomic dependency " .. sp.id)
            local arc = assert(atomic.find_dep_lib(d, { sp.lib }, { static_only = true }),
                "missing static archive for " .. sp.id)
            archives[#archives + 1] = arc
        end

        local verInfo = atomic.parse_semver(ctx.version) or { version = ctx.version, major = 1 }
        atomic.assemble_library(ctx, {
            lib_name = "b2",
            atom_archives = archives,
            shared = isShared,
            version = verInfo.version,
            soversion = "1",
            languages = "C",
            cmake_defines = (isShared and prof.os == "windows") and { CMAKE_WINDOWS_EXPORT_ALL_SYMBOLS = "ON" } or nil,
        })

        return common.export_lib_metadata(ctx, atomic, prof, {
            lib_name = "b2",
            cmake_package = "libb2",
            cmake_target = "libb2::b2",
            pc_name = "libb2",
            pc_description = "C library providing BLAKE2b, BLAKE2s, BLAKE2bp, BLAKE2sp (thin-assembled)",
            pc_requires = { "libb2-headers" },
            version = verInfo.version,
            soversion = "1",
            shared = isShared,
            hdr_inc = hdrInc,
            find_deps = {
                { package = "libb2Headers", key = hdrDep.key, target = "libb2::headers" },
            },
            link_libraries = { "libb2::headers" },
        })
    end,
}
