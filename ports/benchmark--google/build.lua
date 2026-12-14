-- Thin Assembly Umbrella for `ports/benchmark--google`
-- Merges pre-built functional atoms (`util`, `sysinfo`, `stats`, 4 reporters, `core`) with ZERO C++ recompilation!
local util = require("gcpkg.util")
local common = load_local("_common.lua")

local ATOMS = {
    { id = "ports/benchmark--google/util",             lib = "benchmark_util" },
    { id = "ports/benchmark--google/sysinfo",          lib = "benchmark_sysinfo" },
    { id = "ports/benchmark--google/stats",            lib = "benchmark_stats" },
    { id = "ports/benchmark--google/reporter-base",    lib = "benchmark_reporter_base" },
    { id = "ports/benchmark--google/reporter-console", lib = "benchmark_reporter_console" },
    { id = "ports/benchmark--google/reporter-json",    lib = "benchmark_reporter_json" },
    { id = "ports/benchmark--google/reporter-csv",     lib = "benchmark_reporter_csv" },
    { id = "ports/benchmark--google/core",             lib = "benchmark_core" },
}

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

        local hdrDep = assert(ctx.dep("ports/benchmark--google/headers"), "missing ports/benchmark--google/headers")
        local hdrInc = (hdrDep.includes and hdrDep.includes[1]) or util.join(hdrDep.prefix, "include")

        local archives = {}
        for _, sp in ipairs(ATOMS) do
            local d = assert(ctx.dep(sp.id), "missing atomic dependency " .. sp.id)
            archives[#archives + 1] = assert(atomic.find_dep_lib(d, { sp.lib }, { static_only = true }),
                "missing static archive for " .. sp.id)
        end

        local verInfo = atomic.parse_semver(ctx.version) or { version = ctx.version, major = 1 }
        atomic.assemble_library(ctx, {
            lib_name = "benchmark",
            atom_archives = archives,
            shared = isShared,
            version = verInfo.version,
            soversion = tostring(verInfo.major or 1),
            languages = "CXX",
            link_libraries = (prof.os ~= "windows") and { "pthread" } or { "shlwapi" },
            cmake_defines = (isShared and prof.os == "windows") and { CMAKE_WINDOWS_EXPORT_ALL_SYMBOLS = "ON" } or nil,
        })

        return common.export_lib_metadata(ctx, atomic, prof, {
            lib_name = "benchmark",
            cmake_package = "benchmark",
            cmake_target = "benchmark::benchmark",
            pc_name = "benchmark",
            pc_description = "Google microbenchmark support library (thin-assembled from 8 functional atoms)",
            pc_requires = { "benchmark-headers" },
            version = verInfo.version,
            soversion = tostring(verInfo.major or 1),
            shared = isShared,
            hdr_inc = hdrInc,
            find_deps = {
                { package = "benchmarkHeaders", key = hdrDep.key, target = "benchmark::headers" },
            },
            link_libraries = { "benchmark::headers" },
        })
    end,
}
