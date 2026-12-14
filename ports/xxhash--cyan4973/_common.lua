-- Shared atomic factory & source-level patch splitter for `ports/xxhash--cyan4973/*`
-- (§7.0.4 Source-Level Decomposition Patching: upstream bundles XXH32, XXH64, and XXH3/XXH128
-- inside one `xxhash.h`/`xxhash.c`. We patch an isolated work copy of `xxhash.h` with verified
-- literal anchors to introduce `#ifndef XXH_NO_XXH32` and `#ifndef XXH_NO_XXH64` guards so each
-- algorithm atom compiles & exports STRICTLY its own disjoint symbol set, ZERO duplicate symbols.)

local util = require("gcpkg.util")
local M = {}

local function patch_xxhash_header_for_split(atomic, srcDir, workDir, portName)
    local srcH = util.join(srcDir, "xxhash.h")
    local dstH = util.join(workDir, "xxhash.h")
    atomic.patch_file_anchors(srcH, dstH, {
        {
            desc = "guard XXH_versionNumber with XXH_NO_XXH32",
            find = "XXH_PUBLIC_API unsigned XXH_versionNumber (void) { return XXH_VERSION_NUMBER; }",
            replace = "#ifndef XXH_NO_XXH32\nXXH_PUBLIC_API unsigned XXH_versionNumber (void) { return XXH_VERSION_NUMBER; }\n#endif /* !XXH_NO_XXH32 */",
        },
        {
            desc = "guard XXH32 implementation start with XXH_NO_XXH32 (keeping XXH_PRIME32_* visible to XXH3)",
            find = "static xxh_u32 XXH32_round(xxh_u32 acc, xxh_u32 input)",
            replace = "#ifndef XXH_NO_XXH32\nstatic xxh_u32 XXH32_round(xxh_u32 acc, xxh_u32 input)",
        },
        {
            desc = "close XXH32 implementation guard after XXH32_hashFromCanonical",
            find = "XXH_PUBLIC_API XXH32_hash_t XXH32_hashFromCanonical(const XXH32_canonical_t* src)\n{\n    return XXH_readBE32(src);\n}",
            replace = "XXH_PUBLIC_API XXH32_hash_t XXH32_hashFromCanonical(const XXH32_canonical_t* src)\n{\n    return XXH_readBE32(src);\n}\n#endif /* !XXH_NO_XXH32 */",
        },
        {
            desc = "guard XXH64 public functions with XXH_NO_XXH64 (keeping XXH64_avalanche/XXH_PRIME64_* visible to XXH3)",
            find = "XXH_PUBLIC_API XXH64_hash_t XXH64 (XXH_NOESCAPE const void* input, size_t len, XXH64_hash_t seed)",
            replace = "#ifndef XXH_NO_XXH64\nXXH_PUBLIC_API XXH64_hash_t XXH64 (XXH_NOESCAPE const void* input, size_t len, XXH64_hash_t seed)",
        },
        {
            desc = "close XXH64 public functions guard after XXH64_hashFromCanonical",
            find = "XXH_PUBLIC_API XXH64_hash_t XXH64_hashFromCanonical(XXH_NOESCAPE const XXH64_canonical_t* src)\n{\n    return XXH_readBE64(src);\n}",
            replace = "XXH_PUBLIC_API XXH64_hash_t XXH64_hashFromCanonical(XXH_NOESCAPE const XXH64_canonical_t* src)\n{\n    return XXH_readBE64(src);\n}\n#endif /* !XXH_NO_XXH64 */",
        },
    }, { port = portName })
    return workDir
end

function M.resolve_inputs(ctx)
    if ctx.mode and ctx.mode ~= "source" then return nil end
    local recipe = ctx.use("plugins/recipe")
    return recipe.resolve_inputs(ctx)
end

function M.export_lib_metadata(ctx, atomic, prof, opts)
    local isShared = opts.shared == true
    local verInfo = atomic.parse_semver(opts.version or ctx.version) or { version = ctx.version, major = 0 }
    local sover = tostring(opts.soversion or verInfo.major or 0)
    local names = atomic.shared_lib_names(opts.lib_name, verInfo.version, sover, prof.os)
    -- Ensure `<prefix>/include` exists even when canonical headers live in sibling `headers` port.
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
    local incDir = util.join(ctx.prefix, "include")
    fs.mkdirs(incDir)
    for _, h in ipairs({ "xxhash.h", "xxh3.h", "xxh_x86dispatch.h" }) do
        local p = util.join(src, h)
        if fs.isfile(p) then fs.copy(p, util.join(incDir, h)) end
    end
    local lic = util.join(src, "LICENSE")
    if fs.isfile(lic) then
        fs.mkdirs(util.join(ctx.prefix, "share", "licenses", "xxhash"))
        fs.copy(lic, util.join(ctx.prefix, "share", "licenses", "xxhash", "LICENSE"))
    end
    local atomic = recipe.atomic
    atomic.write_cmake_config({
        prefix = ctx.prefix,
        package = "xxHashHeaders",
        target = "xxHash::headers",
        version = ctx.version,
        kind = "INTERFACE",
        artifact_key = ctx.key,
    })
    atomic.write_pc({
        prefix = ctx.prefix,
        name = "xxhash-headers",
        description = "Canonical public headers for xxHash",
        version = ctx.version,
        libs = {},
    })
    return {
        includes = { incDir },
        cmake_dirs = { util.join(ctx.prefix, "lib", "cmake", "xxHashHeaders") },
        pkgconfig_dirs = { util.join(ctx.prefix, "lib", "pkgconfig") },
        exports_link_artifacts = false,
    }
end

function M.build_algorithm_atom(cfg)
    return function(ctx)
        local recipe = ctx.use("plugins/recipe")
        local tc = ctx.use("plugins/toolchain/c-toolchain")
        local atomic = recipe.atomic
        local prof = tc.target_profile(ctx.target_facts)
        local isShared = ctx.active_features and ctx.active_features.shared == true

        local src = recipe.acquire_source(ctx)
        local hdrDep = assert(ctx.dep("ports/xxhash--cyan4973/headers"), "missing ports/xxhash--cyan4973/headers")
        local hdrInc = (hdrDep.includes and hdrDep.includes[1]) or util.join(hdrDep.prefix, "include")

        local workSrc = util.join(ctx.build_dir, "patched_src")
        ctx.fs.mkdirs(workSrc)

        local sources, incDirs, defines = {}, {}, {}
        for _, d in ipairs(cfg.defines or {}) do defines[#defines + 1] = d end

        if cfg.use_patched_xxhash then
            patch_xxhash_header_for_split(atomic, src, workSrc, ctx.name)
            local xxh3h = util.join(src, "xxh3.h")
            if ctx.fs.isfile(xxh3h) then ctx.fs.copy(xxh3h, util.join(workSrc, "xxh3.h")) end
            local tuPath = util.join(workSrc, cfg.name .. ".c")
            ctx.fs.write(tuPath, table.concat({
                "#define XXH_STATIC_LINKING_ONLY",
                "#define XXH_IMPLEMENTATION",
                '#include "xxhash.h"',
                "",
            }, "\n"))
            sources[#sources + 1] = tuPath
            incDirs[#incDirs + 1] = workSrc
            incDirs[#incDirs + 1] = hdrInc
        else
            for _, rel in ipairs(cfg.sources or {}) do
                sources[#sources + 1] = util.join(src, rel)
            end
            incDirs[#incDirs + 1] = hdrInc
            incDirs[#incDirs + 1] = src
        end

        if isShared and prof.os == "windows" then
            defines[#defines + 1] = "XXH_EXPORT"
        end

        local cflags = {}
        if prof.os ~= "windows" then
            cflags[#cflags + 1] = "-Wno-unused-function"
            for _, f in ipairs(cfg.extra_cflags or {}) do cflags[#cflags + 1] = f end
        end

        local verInfo = atomic.parse_semver(ctx.version) or { version = ctx.version, major = 0 }
        atomic.build_atomic_lib(ctx, {
            lib_name = cfg.lib_name,
            version = verInfo.version,
            soversion = tostring(verInfo.major or 0),
            shared = isShared,
            languages = "C",
            sources = sources,
            include_dirs = incDirs,
            defines = defines,
            cflags = cflags,
            cmake_defines = (isShared and prof.os == "windows") and { CMAKE_WINDOWS_EXPORT_ALL_SYMBOLS = "ON" } or nil,
        })

        return M.export_lib_metadata(ctx, atomic, prof, {
            lib_name = cfg.lib_name,
            cmake_package = cfg.cmake_package,
            cmake_target = "xxHash::" .. cfg.cmake_target,
            pc_name = cfg.pc_name,
            pc_description = cfg.pc_description,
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
    end
end

return M
