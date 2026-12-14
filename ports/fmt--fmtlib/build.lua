-- Thin Assembly Umbrella for `ports/fmt--fmtlib`
-- Merges pre-built `format` + optional `os` atoms with ZERO C++ recompilation!
local util = require("gcpkg.util")
local common = load_local("_common.lua")

return {
    build = function(ctx)
        if ctx.mode and ctx.mode ~= "source" then
            local ch = ctx.use("plugins/channels/" .. ctx.mode)
            return ch.install(ctx, ctx.mode_def.channel)
        end
        local recipe = ctx.use("plugins/recipe")
        local tc = ctx.use("plugins/toolchain/c-toolchain")
        local atomic = recipe.atomic
        local prof = tc.target_profile(ctx.target_facts)
        local isShared = ctx.active_features and ctx.active_features.shared == true

        local hdrDep = assert(ctx.dep("ports/fmt--fmtlib/headers"), "missing ports/fmt--fmtlib/headers")
        local hdrInc = (hdrDep.includes and hdrDep.includes[1]) or util.join(hdrDep.prefix, "include")

        local archives = {}
        local fmtAtom = assert(ctx.dep("ports/fmt--fmtlib/format"), "missing ports/fmt--fmtlib/format")
        archives[#archives + 1] = assert(atomic.find_dep_lib(fmtAtom, { "fmt_format" }, { static_only = true }))
        local osAtom = ctx.dep("ports/fmt--fmtlib/os")
        if osAtom then
            archives[#archives + 1] = assert(atomic.find_dep_lib(osAtom, { "fmt_os" }, { static_only = true }))
        end

        local verInfo = atomic.parse_semver(ctx.version) or { version = ctx.version, major = 12 }
        atomic.assemble_library(ctx, {
            lib_name = "fmt",
            atom_archives = archives,
            shared = isShared,
            version = verInfo.version,
            soversion = tostring(verInfo.major or 12),
            languages = "CXX",
            cmake_defines = (isShared and prof.os == "windows") and { CMAKE_WINDOWS_EXPORT_ALL_SYMBOLS = "ON" } or nil,
        })

        return common.export_lib_metadata(ctx, atomic, prof, {
            lib_name = "fmt",
            cmake_package = "fmt",
            cmake_target = "fmt::fmt",
            pc_name = "fmt",
            pc_description = "A modern formatting library (thin-assembled from format + os atoms)",
            pc_requires = { "fmt-headers" },
            version = verInfo.version,
            soversion = tostring(verInfo.major or 12),
            shared = isShared,
            hdr_inc = hdrInc,
            find_deps = {
                { package = "fmtHeaders", key = hdrDep.key, target = "fmt::fmt-header-only" },
            },
            link_libraries = { "fmt::fmt-header-only" },
        })
    end,
}
