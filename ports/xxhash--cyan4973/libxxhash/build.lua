-- Thin Assembly Port for `ports/xxhash--cyan4973/libxxhash`
-- Merges pre-built xxh32 + xxh64 + xxh3 [+ x86dispatch] atoms with ZERO C recompilation!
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

        local hdrDep = assert(ctx.dep("ports/xxhash--cyan4973/headers"), "missing ports/xxhash--cyan4973/headers")
        local hdrInc = (hdrDep.includes and hdrDep.includes[1]) or util.join(hdrDep.prefix, "include")

        local atomSpecs = {
            { id = "ports/xxhash--cyan4973/xxh32", lib = "xxh32" },
            { id = "ports/xxhash--cyan4973/xxh64", lib = "xxh64" },
            { id = "ports/xxhash--cyan4973/xxh3",  lib = "xxh3" },
        }
        if ctx.active_features and ctx.active_features.dispatch then
            atomSpecs[#atomSpecs + 1] = { id = "ports/xxhash--cyan4973/x86dispatch", lib = "xxh_x86dispatch" }
        end

        local archives = {}
        for _, sp in ipairs(atomSpecs) do
            local d = assert(ctx.dep(sp.id), "missing atomic dependency " .. sp.id)
            local arc = assert(atomic.find_dep_lib(d, { sp.lib }, { static_only = true }),
                "missing static archive for " .. sp.id)
            archives[#archives + 1] = arc
        end

        local verInfo = atomic.parse_semver(ctx.version) or { version = ctx.version, major = 0 }
        atomic.assemble_library(ctx, {
            lib_name = "xxhash",
            atom_archives = archives,
            shared = isShared,
            version = verInfo.version,
            soversion = tostring(verInfo.major or 0),
            languages = "C",
            cmake_defines = (isShared and prof.os == "windows") and { CMAKE_WINDOWS_EXPORT_ALL_SYMBOLS = "ON" } or nil,
        })

        return common.export_lib_metadata(ctx, atomic, prof, {
            lib_name = "xxhash",
            cmake_package = "xxHash",
            cmake_target = "xxHash::xxhash",
            pc_name = "libxxhash",
            pc_description = "Extremely fast non-cryptographic hash algorithm (thin-assembled from xxh32/xxh64/xxh3)",
            pc_requires = { "xxhash-headers" },
            version = verInfo.version,
            soversion = tostring(verInfo.major or 0),
            shared = isShared,
            hdr_inc = hdrInc,
            find_deps = {
                { package = "xxHashHeaders", key = hdrDep.key, target = "xxHash::headers" },
            },
            link_libraries = { "xxHash::headers" },
        })
    end,
}
