-- Thin Assembly Umbrella for `ports/simdjson`
-- Merges pre-built functional & ISA kernel atoms with ZERO C++ recompilation!
local util = require("gcpkg.util")
local common = load_local("_common.lua")

local CORE_ATOMS = {
    { id = "ports/simdjson/error-tables",         lib = "simdjson_error_tables" },
    { id = "ports/simdjson/jsoncharutils-tables", lib = "simdjson_jsoncharutils_tables" },
    { id = "ports/simdjson/numberparsing-tables", lib = "simdjson_numberparsing_tables" },
    { id = "ports/simdjson/simdprune-tables",     lib = "simdjson_simdprune_tables" },
    { id = "ports/simdjson/from-chars",           lib = "simdjson_from_chars" },
    { id = "ports/simdjson/to-chars",             lib = "simdjson_to_chars" },
    { id = "ports/simdjson/dispatch",             lib = "simdjson_dispatch" },
    { id = "ports/simdjson/fallback",             lib = "simdjson_fallback" },
}

local ARCH_ISA_ATOMS = {
    x86_64 = {
        { id = "ports/simdjson/westmere", lib = "simdjson_westmere" },
        { id = "ports/simdjson/haswell",  lib = "simdjson_haswell" },
        { id = "ports/simdjson/icelake",  lib = "simdjson_icelake" },
    },
    aarch64 = {
        { id = "ports/simdjson/arm64", lib = "simdjson_arm64" },
    },
    ppc64 = {
        { id = "ports/simdjson/ppc64", lib = "simdjson_ppc64" },
    },
    ppc64le = {
        { id = "ports/simdjson/ppc64", lib = "simdjson_ppc64" },
    },
    loongarch64 = {
        { id = "ports/simdjson/lsx",  lib = "simdjson_lsx" },
        { id = "ports/simdjson/lasx", lib = "simdjson_lasx" },
    },
    riscv64 = {
        { id = "ports/simdjson/rvv-vls", lib = "simdjson_rvv_vls" },
    },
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

        local hdrDep = assert(ctx.dep("ports/simdjson/headers"), "missing ports/simdjson/headers")
        local hdrInc = (hdrDep.includes and hdrDep.includes[1]) or util.join(hdrDep.prefix, "include")

        local archives = {}
        local function add_atom(sp)
            local d = ctx.dep(sp.id)
            if not d then return end
            local arc = assert(atomic.find_dep_lib(d, { sp.lib }, { static_only = true }),
                "missing static archive for " .. sp.id)
            archives[#archives + 1] = arc
        end
        for _, sp in ipairs(CORE_ATOMS) do add_atom(sp) end
        for _, sp in ipairs(ARCH_ISA_ATOMS[prof.arch] or {}) do add_atom(sp) end

        local verInfo = atomic.parse_semver(ctx.version) or { version = ctx.version, major = 5 }
        atomic.assemble_library(ctx, {
            lib_name = "simdjson",
            atom_archives = archives,
            shared = isShared,
            version = verInfo.version,
            soversion = tostring(verInfo.major or 5),
            languages = "CXX",
            cmake_defines = (isShared and prof.os == "windows") and { CMAKE_WINDOWS_EXPORT_ALL_SYMBOLS = "ON" } or nil,
        })

        return common.export_lib_metadata(ctx, atomic, prof, {
            lib_name = "simdjson",
            cmake_package = "simdjson",
            cmake_target = "simdjson::simdjson",
            pc_name = "simdjson",
            pc_description = "Parsing gigabytes of JSON per second (thin-assembled from functional + per-ISA atoms)",
            pc_requires = { "simdjson-headers" },
            version = verInfo.version,
            soversion = tostring(verInfo.major or 5),
            shared = isShared,
            hdr_inc = hdrInc,
            find_deps = {
                { package = "simdjsonHeaders", key = hdrDep.key, target = "simdjson::headers" },
            },
            link_libraries = { "simdjson::headers" },
        })
    end,
}
