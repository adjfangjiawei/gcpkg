-- Thin Assembly Port for `ports/bzip2--sourceware/libbz2`
-- Merges pre-built tables + huffman + compress + decompress + bzlib atoms with ZERO C recompilation!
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

        local hdrDep = assert(ctx.dep("ports/bzip2--sourceware/headers"), "missing ports/bzip2--sourceware/headers")
        local hdrInc = (hdrDep.includes and hdrDep.includes[1]) or util.join(hdrDep.prefix, "include")

        local archives = {}
        for _, sp in ipairs({
            { id = "ports/bzip2--sourceware/tables",     lib = "bz2_tables" },
            { id = "ports/bzip2--sourceware/huffman",    lib = "bz2_huffman" },
            { id = "ports/bzip2--sourceware/compress",   lib = "bz2_compress" },
            { id = "ports/bzip2--sourceware/decompress", lib = "bz2_decompress" },
            { id = "ports/bzip2--sourceware/bzlib",      lib = "bz2_bzlib" },
        }) do
            local d = assert(ctx.dep(sp.id), "missing atomic dependency " .. sp.id)
            local arc = assert(atomic.find_dep_lib(d, { sp.lib }, { static_only = true }),
                "missing static archive for " .. sp.id)
            archives[#archives + 1] = arc
        end

        local verInfo = atomic.parse_semver(ctx.version) or { version = ctx.version, major = 1 }
        atomic.assemble_library(ctx, {
            lib_name = "bz2",
            atom_archives = archives,
            shared = isShared,
            version = verInfo.version,
            soversion = "1.0",
            languages = "C",
            cmake_defines = (isShared and prof.os == "windows") and { CMAKE_WINDOWS_EXPORT_ALL_SYMBOLS = "ON" } or nil,
        })

        return common.export_lib_metadata(ctx, atomic, prof, {
            lib_name = "bz2",
            cmake_package = "BZip2",
            cmake_target = "BZip2::BZip2",
            pc_name = "bzip2",
            pc_file = "bzip2",
            pc_description = "bzip2 lossless compression library (thin-assembled)",
            pc_requires = { "bzip2-headers" },
            version = verInfo.version,
            soversion = "1.0",
            shared = isShared,
            hdr_inc = hdrInc,
            find_deps = {
                { package = "BZip2Headers", key = hdrDep.key, target = "BZip2::headers" },
            },
            link_libraries = { "BZip2::headers" },
        })
    end,
}
