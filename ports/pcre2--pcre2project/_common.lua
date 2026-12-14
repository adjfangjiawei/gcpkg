-- Shared atomic factory for `ports/pcre2--pcre2project/*`
-- ZERO upstream CMakeLists.txt! Bit-width (8/16/32) is selected orthogonally via features
-- (`width8`/`width16`/`width32`) on the 7 functional atoms, then thin-assembled into
-- `pcre2-8`, `pcre2-16`, `pcre2-32`; `pcre2-posix` is a separate independent atom!
local util = require("gcpkg.util")
local M = {}

function M.resolve_inputs(ctx)
    if ctx.mode and ctx.mode ~= "source" then return nil end
    local recipe = ctx.use("plugins/recipe")
    return recipe.resolve_inputs(ctx)
end

function M.active_width(ctx)
    local af = ctx.active_features or {}
    if af.width32 then return 32 end
    if af.width16 then return 16 end
    return 8
end

function M.export_lib_metadata(ctx, atomic, prof, opts)
    local isShared = opts.shared == true
    local verInfo = atomic.parse_semver(opts.version or ctx.version) or { version = ctx.version, major = 0 }
    local sover = tostring(opts.soversion or "0")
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
        compile_definitions = (not isShared) and { "PCRE2_STATIC" } or {},
        artifact_key = ctx.key,
    })
    atomic.write_pc({
        prefix = ctx.prefix,
        name = opts.pc_name,
        file = opts.pc_file or opts.pc_name,
        description = opts.pc_description or opts.pc_name,
        version = verInfo.version,
        requires = opts.pc_requires,
        libs = { "-l" .. opts.lib_name },
        cflags = (not isShared) and { "-DPCRE2_STATIC" } or {},
    })
    local incs = {}
    if opts.hdr_inc then incs[#incs + 1] = opts.hdr_inc end
    return {
        includes = incs,
        libdirs = { util.join(ctx.prefix, "lib") },
        libs = { opts.lib_name },
        defines = (not isShared) and { "PCRE2_STATIC" } or {},
        linkage = isShared and "shared" or "static",
        cmake_dirs = { util.join(ctx.prefix, "lib", "cmake", opts.cmake_package) },
        pkgconfig_dirs = { util.join(ctx.prefix, "lib", "pkgconfig") },
    }
end

function M.build_config(ctx)
    local recipe = ctx.use("plugins/recipe")
    local tc = ctx.use("plugins/toolchain/c-toolchain")
    local atomic = recipe.atomic
    local prof = tc.target_profile(ctx.target_facts)
    local fs = ctx.fs
    local src = recipe.acquire_source(ctx)

    local incDir = util.join(ctx.prefix, "include")
    local privInc = util.join(incDir, "gcpkg_pcre2_config")
    fs.mkdirs(privInc)

    local pcre2hGen = util.join(src, "src", "pcre2.h.generic")
    local pcre2hIn = util.join(src, "src", "pcre2.h.in")
    if fs.isfile(pcre2hGen) then
        fs.copy(pcre2hGen, util.join(incDir, "pcre2.h"))
    else
        assert(fs.isfile(pcre2hIn), "pcre2/config: missing src/pcre2.h.generic and src/pcre2.h.in")
        local verInfo = atomic.parse_semver(ctx.version) or { major = 10, minor = 45 }
        local txt = fs.read(pcre2hIn)
            :gsub("@PCRE2_MAJOR@", tostring(verInfo.major))
            :gsub("@PCRE2_MINOR@", tostring(verInfo.minor))
            :gsub("@PCRE2_PRERELEASE@", "")
            :gsub("@PCRE2_DATE@", "2025-01-01")
        fs.write(util.join(incDir, "pcre2.h"), txt)
    end
    local posixH = util.join(src, "src", "pcre2posix.h")
    assert(fs.isfile(posixH), "pcre2/config: missing src/pcre2posix.h")
    fs.copy(posixH, util.join(incDir, "pcre2posix.h"))

    local macroPath = util.join(ctx.port_dir, "..", "platform_macros.yaml")
    local tableDef = gcpkg.yaml.parse(assert(fs.read(macroPath), "pcre2/config: missing " .. macroPath))
    local macros = atomic.resolve_platform_macros(tableDef, prof)
    atomic.render_config_h({
        output = util.join(privInc, "config.h"),
        guard = "GCPKG_PCRE2_CONFIG_H",
        macros = macros,
    })

    local lic = util.join(src, "LICENCE.md")
    if fs.isfile(lic) then
        fs.mkdirs(util.join(ctx.prefix, "share", "licenses", "pcre2"))
        fs.copy(lic, util.join(ctx.prefix, "share", "licenses", "pcre2", "LICENCE.md"))
    end

    atomic.write_cmake_config({
        prefix = ctx.prefix,
        package = "PCRE2Config",
        target = "PCRE2::config",
        version = ctx.version,
        kind = "INTERFACE",
        artifact_key = ctx.key,
    })
    atomic.write_pc({
        prefix = ctx.prefix,
        name = "libpcre2-config",
        description = "L0 pure-platform config.h and public headers for PCRE2",
        version = ctx.version,
        libs = {},
    })
    return {
        includes = { incDir },
        private_includes = { privInc },
        cmake_dirs = { util.join(ctx.prefix, "lib", "cmake", "PCRE2Config") },
        pkgconfig_dirs = { util.join(ctx.prefix, "lib", "pkgconfig") },
        exports_link_artifacts = false,
    }
end

function M.build_atom(cfg)
    return function(ctx)
        local recipe = ctx.use("plugins/recipe")
        local tc = ctx.use("plugins/toolchain/c-toolchain")
        local atomic = recipe.atomic
        local prof = tc.target_profile(ctx.target_facts)
        local af = ctx.active_features or {}
        local isShared = af.shared == true
        local width = cfg.fixed_width or M.active_width(ctx)

        local src = recipe.acquire_source(ctx)
        local cfgDep = assert(ctx.dep("ports/pcre2--pcre2project/config"), "missing ports/pcre2--pcre2project/config")
        local cfgInc = (cfgDep.includes and cfgDep.includes[1]) or util.join(cfgDep.prefix, "include")
        local privInc = util.join(cfgDep.prefix, "include", "gcpkg_pcre2_config")

        local sources = {}
        local workGen = util.join(ctx.build_dir, "gen_src")
        ctx.fs.mkdirs(workGen)
        for _, rel in ipairs(cfg.sources or {}) do
            if rel == "GENERATED_CHARTABLES" then
                local dist = util.join(src, "src", "pcre2_chartables.c.dist")
                assert(ctx.fs.isfile(dist), "pcre2/tables: missing src/pcre2_chartables.c.dist")
                local dst = util.join(workGen, "pcre2_chartables.c")
                ctx.fs.copy(dist, dst)
                sources[#sources + 1] = dst
            else
                local sp = util.join(src, rel)
                if ctx.fs.isfile(sp) then
                    sources[#sources + 1] = sp
                elseif not (cfg.optional_sources and cfg.optional_sources[rel]) then
                    error("pcre2/" .. cfg.name .. ": missing source " .. sp)
                end
            end
        end

        local defines = {
            "HAVE_CONFIG_H",
            "PCRE2_CODE_UNIT_WIDTH=" .. tostring(width),
            "SUPPORT_PCRE2_" .. tostring(width) .. "=1",
        }
        if not isShared then defines[#defines + 1] = "PCRE2_STATIC" end
        if cfg.enable_jit or af.jit then defines[#defines + 1] = "SUPPORT_JIT=1" end
        for _, d in ipairs(cfg.defines or {}) do defines[#defines + 1] = d end

        local libName = cfg.lib_name_fmt and string.format(cfg.lib_name_fmt, width) or cfg.lib_name
        local cmPkg = cfg.cmake_package_fmt and string.format(cfg.cmake_package_fmt, width) or cfg.cmake_package
        local cmTgt = cfg.cmake_target_fmt and string.format(cfg.cmake_target_fmt, width) or cfg.cmake_target
        local pcName = cfg.pc_name_fmt and string.format(cfg.pc_name_fmt, width) or cfg.pc_name

        local linkLibs, depKeys = {}, {}
        local findDeps = {
            { package = "PCRE2Config", key = cfgDep.key, target = "PCRE2::config" },
        }
        local linkTargets = { "PCRE2::config" }
        local pcRequires = { "libpcre2-config" }
        for _, ds in ipairs(cfg.deps or {}) do
            local d = assert(ctx.dep(ds.id), "missing dependency " .. ds.id)
            local dl = ds.lib_fmt and string.format(ds.lib_fmt, width) or ds.lib
            local lp = assert(atomic.find_dep_lib(d, { dl }), "missing library for " .. ds.id)
            linkLibs[#linkLibs + 1] = lp
            depKeys[#depKeys + 1] = d.key
            local dp = ds.cmake_package_fmt and string.format(ds.cmake_package_fmt, width) or ds.cmake_package
            local dt = ds.cmake_target_fmt and string.format(ds.cmake_target_fmt, width) or ds.cmake_target
            findDeps[#findDeps + 1] = { package = dp, key = d.key, target = dt }
            linkTargets[#linkTargets + 1] = dt
            local dpc = ds.pc_name_fmt and string.format(ds.pc_name_fmt, width) or ds.pc_name
            if dpc then pcRequires[#pcRequires + 1] = dpc end
        end

        local verInfo = atomic.parse_semver(ctx.version) or { version = ctx.version, major = 10 }
        atomic.build_atomic_lib(ctx, {
            lib_name = libName,
            version = verInfo.version,
            soversion = "0",
            shared = isShared,
            languages = "C",
            sources = sources,
            include_dirs = { privInc, cfgInc, util.join(src, "src") },
            defines = defines,
            link_libs = linkLibs,
            dep_keys = depKeys,
            cmake_defines = (isShared and prof.os == "windows") and { CMAKE_WINDOWS_EXPORT_ALL_SYMBOLS = "ON" } or nil,
        })

        return M.export_lib_metadata(ctx, atomic, prof, {
            lib_name = libName,
            cmake_package = cmPkg,
            cmake_target = "PCRE2::" .. cmTgt,
            pc_name = pcName,
            pc_description = cfg.pc_description,
            pc_requires = pcRequires,
            version = verInfo.version,
            soversion = "0",
            shared = isShared,
            hdr_inc = cfgInc,
            find_deps = findDeps,
            link_libraries = linkTargets,
        })
    end
end

function M.build_width_assembly(width)
    return function(ctx)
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
        local af = ctx.active_features or {}
        local isShared = af.shared == true

        local cfgDep = assert(ctx.dep("ports/pcre2--pcre2project/config"), "missing ports/pcre2--pcre2project/config")
        local cfgInc = (cfgDep.includes and cfgDep.includes[1]) or util.join(cfgDep.prefix, "include")

        local atomSpecs = {
            { id = "ports/pcre2--pcre2project/tables",       lib = "pcre2_tables_" .. width },
            { id = "ports/pcre2--pcre2project/compile",      lib = "pcre2_compile_" .. width },
            { id = "ports/pcre2--pcre2project/match-interp", lib = "pcre2_match_interp_" .. width },
            { id = "ports/pcre2--pcre2project/match-dfa",    lib = "pcre2_match_dfa_" .. width },
            { id = "ports/pcre2--pcre2project/jit",          lib = "pcre2_jit_" .. width },
            { id = "ports/pcre2--pcre2project/substitute",   lib = "pcre2_substitute_" .. width },
            { id = "ports/pcre2--pcre2project/serialize",    lib = "pcre2_serialize_" .. width },
        }
        local archives = {}
        for _, sp in ipairs(atomSpecs) do
            local d = assert(ctx.dep(sp.id), "missing atomic dependency " .. sp.id)
            local arc = assert(atomic.find_dep_lib(d, { sp.lib }, { static_only = true }),
                "missing static archive for " .. sp.id)
            archives[#archives + 1] = arc
        end

        local libName = "pcre2-" .. tostring(width)
        local verInfo = atomic.parse_semver(ctx.version) or { version = ctx.version, major = 10 }
        atomic.assemble_library(ctx, {
            lib_name = libName,
            atom_archives = archives,
            shared = isShared,
            version = verInfo.version,
            soversion = "0",
            languages = "C",
            cmake_defines = (isShared and prof.os == "windows") and { CMAKE_WINDOWS_EXPORT_ALL_SYMBOLS = "ON" } or nil,
        })

        return M.export_lib_metadata(ctx, atomic, prof, {
            lib_name = libName,
            cmake_package = "PCRE2_" .. tostring(width),
            cmake_target = "PCRE2::" .. tostring(width) .. "BIT",
            pc_name = "libpcre2-" .. tostring(width),
            pc_file = "libpcre2-" .. tostring(width),
            pc_description = "PCRE2 " .. tostring(width) .. "-bit regular expression library (thin-assembled)",
            pc_requires = { "libpcre2-config" },
            version = verInfo.version,
            soversion = "0",
            shared = isShared,
            hdr_inc = cfgInc,
            find_deps = {
                { package = "PCRE2Config", key = cfgDep.key, target = "PCRE2::config" },
            },
            link_libraries = { "PCRE2::config" },
        })
    end
end

return M
