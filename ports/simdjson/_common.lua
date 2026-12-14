-- Shared atomic factory for `ports/simdjson/*` (v5.4.1).
-- Zero singleheader amalgamation, zero official CMake configure!
-- Each functional unit (`error-tables`, `jsoncharutils-tables`, `numberparsing-tables`,
-- `simdprune-tables`, `from-chars`, `to-chars`, `dispatch`) and each ISA kernel
-- (`fallback`, `westmere`, `haswell`, `icelake`, `arm64`, `ppc64`, `lasx`, `lsx`, `rvv-vls`)
-- compiles ONLY its own single upstream `.cpp` file into an independent atomic library,
-- and the umbrella `ports/simdjson` thin-assembles them with ZERO C++ recompilation.
local util = require("gcpkg.util")
local M = {}

function M.resolve_inputs(ctx)
    if ctx.mode and ctx.mode ~= "source" then return nil end
    local recipe = ctx.use("plugins/recipe")
    return recipe.resolve_inputs(ctx)
end

function M.export_lib_metadata(ctx, atomic, prof, opts)
    local isShared = opts.shared == true
    local verInfo = atomic.parse_semver(opts.version or ctx.version) or { version = ctx.version, major = 5 }
    local sover = tostring(opts.soversion or verInfo.major or 5)
    local names = atomic.shared_lib_names(opts.lib_name, verInfo.version, sover, prof.os)
    ctx.fs.mkdirs(util.join(ctx.prefix, "include"))
    local loc = isShared and ((prof.os == "windows") and ("bin/" .. names.real) or ("lib/" .. names.real))
        or ("lib/" .. names.static)
    atomic.write_cmake_config({
        prefix = ctx.prefix,
        package = opts.cmake_package,
        target = opts.cmake_target,
        alias = opts.cmake_alias,
        version = verInfo.version,
        kind = isShared and "SHARED" or "STATIC",
        location = loc,
        soname = isShared and names.soname or nil,
        find_deps = opts.find_deps,
        link_libraries = opts.link_libraries,
        artifact_key = ctx.key,
    })
    atomic.write_pc({
        prefix = ctx.prefix,
        name = opts.pc_name,
        description = opts.pc_description or opts.pc_name,
        version = verInfo.version,
        requires = opts.pc_requires,
        libs = { "-l" .. opts.lib_name },
    })
    local incs = {}
    if opts.hdr_inc then incs[#incs + 1] = opts.hdr_inc end
    return {
        includes = incs,
        libdirs = { util.join(ctx.prefix, "lib") },
        libs = { opts.lib_name },
        linkage = isShared and "shared" or "static",
        cmake_dirs = { util.join(ctx.prefix, "lib", "cmake", opts.cmake_package) },
        pkgconfig_dirs = { util.join(ctx.prefix, "lib", "pkgconfig") },
    }
end

function M.build_headers(ctx)
    local recipe = ctx.use("plugins/recipe")
    local fs = ctx.fs
    local src = recipe.acquire_source(ctx)
    local incDst = util.join(ctx.prefix, "include")
    fs.mkdirs(incDst)
    fs.copy_tree(util.join(src, "include"), incDst)
    local atomic = recipe.atomic
    atomic.write_cmake_config({
        prefix = ctx.prefix,
        package = "simdjsonHeaders",
        target = "simdjson::headers",
        version = ctx.version,
        kind = "INTERFACE",
        artifact_key = ctx.key,
    })
    atomic.write_pc({
        prefix = ctx.prefix,
        name = "simdjson-headers",
        description = "Canonical public headers for simdjson",
        version = ctx.version,
        libs = {},
    })
    return {
        includes = { incDst },
        cmake_dirs = { util.join(ctx.prefix, "lib", "cmake", "simdjsonHeaders") },
        pkgconfig_dirs = { util.join(ctx.prefix, "lib", "pkgconfig") },
        exports_link_artifacts = false,
    }
end

-- Build a single functional or ISA kernel atom by generating a minimal 1-unit TU wrapper
-- that includes `<base.h>` (+ generic stage headers for ISA kernels) and ONLY `cfg.unit_cpp`.
function M.build_atom(cfg)
    return function(ctx)
        local recipe = ctx.use("plugins/recipe")
        local tc = ctx.use("plugins/toolchain/c-toolchain")
        local atomic = recipe.atomic
        local prof = tc.target_profile(ctx.target_facts)
        local isShared = ctx.active_features and ctx.active_features.shared == true

        local src = recipe.acquire_source(ctx)
        local hdrDep = assert(ctx.dep("ports/simdjson/headers"), "missing ports/simdjson/headers")
        local hdrInc = (hdrDep.includes and hdrDep.includes[1]) or util.join(hdrDep.prefix, "include")

        local tuDir = util.join(ctx.build_dir, "atom_tu")
        ctx.fs.mkdirs(tuDir)
        local tuLines = {
            "#define SIMDJSON_SRC_SIMDJSON_CPP",
            "#include <base.h>",
            "SIMDJSON_PUSH_DISABLE_UNUSED_WARNINGS",
        }
        if cfg.with_generic_deps then
            tuLines[#tuLines + 1] = "#include <simdjson/generic/dependencies.h>"
            tuLines[#tuLines + 1] = "#include <generic/dependencies.h>"
            tuLines[#tuLines + 1] = "#include <generic/stage1/dependencies.h>"
            tuLines[#tuLines + 1] = "#include <generic/stage2/dependencies.h>"
        end
        if cfg.is_isa_kernel then
            tuLines[#tuLines + 1] = "#define SIMDJSON_CONDITIONAL_INCLUDE"
            if cfg.guard_macro then
                tuLines[#tuLines + 1] = "#if " .. cfg.guard_macro
            end
            tuLines[#tuLines + 1] = "#include <" .. cfg.unit_cpp .. ">"
            if cfg.guard_macro then
                tuLines[#tuLines + 1] = "#endif"
            end
            tuLines[#tuLines + 1] = "#undef SIMDJSON_CONDITIONAL_INCLUDE"
        else
            tuLines[#tuLines + 1] = "#include <" .. cfg.unit_cpp .. ">"
        end
        tuLines[#tuLines + 1] = "SIMDJSON_POP_DISABLE_UNUSED_WARNINGS"
        local tuFile = util.join(tuDir, cfg.lib_name .. ".cpp")
        ctx.fs.write(tuFile, table.concat(tuLines, "\n") .. "\n")

        local defs = { "SIMDJSON_THREADS_ENABLED=1" }
        for _, d in ipairs(cfg.defines or {}) do defs[#defs + 1] = d end

        local verInfo = atomic.parse_semver(ctx.version) or { version = ctx.version, major = 5 }
        atomic.build_atomic_lib(ctx, {
            lib_name = cfg.lib_name,
            sources = { tuFile },
            include_dirs = { hdrInc, util.join(src, "src") },
            defines = defs,
            compile_options = { "-std=c++17" },
            shared = isShared,
            version = verInfo.version,
            soversion = tostring(verInfo.major or 5),
            languages = "CXX",
            cmake_defines = (isShared and prof.os == "windows") and { CMAKE_WINDOWS_EXPORT_ALL_SYMBOLS = "ON" } or nil,
        })

        return M.export_lib_metadata(ctx, atomic, prof, {
            lib_name = cfg.lib_name,
            cmake_package = cfg.cmake_package,
            cmake_target = cfg.cmake_target,
            pc_name = cfg.pc_name or cfg.lib_name,
            pc_description = cfg.description,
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
    end
end

return M
