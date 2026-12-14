-- Thin Assembly Port for `ports/zlib--madler/libz`
-- Merges pre-built zutil + adler32 + crc32 + deflate + inflate + gzio atoms with ZERO C recompilation!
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

        local hdrDep = assert(ctx.dep("ports/zlib--madler/headers"), "missing ports/zlib--madler/headers")
        local hdrInc = (hdrDep.includes and hdrDep.includes[1]) or util.join(hdrDep.prefix, "include")

        local archives = {}
        for _, sp in ipairs({
            { id = "ports/zlib--madler/zutil",   lib = "z_zutil" },
            { id = "ports/zlib--madler/adler32", lib = "z_adler32" },
            { id = "ports/zlib--madler/crc32",   lib = "z_crc32" },
            { id = "ports/zlib--madler/deflate", lib = "z_deflate" },
            { id = "ports/zlib--madler/inflate", lib = "z_inflate" },
            { id = "ports/zlib--madler/gzio",    lib = "z_gzio" },
        }) do
            local d = assert(ctx.dep(sp.id), "missing atomic dependency " .. sp.id)
            local arc = assert(atomic.find_dep_lib(d, { sp.lib }, { static_only = true }),
                "missing static archive for " .. sp.id)
            archives[#archives + 1] = arc
        end

        local verInfo = atomic.parse_semver(ctx.version) or { version = ctx.version, major = 1 }
        atomic.assemble_library(ctx, {
            lib_name = "z",
            atom_archives = archives,
            shared = isShared,
            version = verInfo.version,
            soversion = "1",
            languages = "C",
            cmake_defines = (isShared and prof.os == "windows") and { CMAKE_WINDOWS_EXPORT_ALL_SYMBOLS = "ON" } or nil,
        })

        return common.export_lib_metadata(ctx, atomic, prof, {
            lib_name = "z",
            cmake_package = "ZLIB",
            cmake_target = "ZLIB::ZLIB",
            pc_name = "zlib",
            pc_file = "zlib",
            pc_description = "zlib compression library (thin-assembled from functional atoms)",
            pc_requires = { "zlib-headers" },
            version = verInfo.version,
            soversion = "1",
            shared = isShared,
            hdr_inc = hdrInc,
            find_deps = {
                { package = "ZLIBHeaders", key = hdrDep.key, target = "ZLIB::headers" },
            },
            link_libraries = { "ZLIB::headers" },
        })
    end,
}
