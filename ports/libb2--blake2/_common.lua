-- Pure behavior-only atomic build factory for ports/libb2--blake2/* (ZERO static values in Lua!)
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local M = {}

local function family_dir_for(ctx)
    local pdir = ctx.port_dir or "."
    if ctx.fs and ctx.fs.isfile(util.join(pdir, "platform_macros.yaml")) then
        return pdir
    end
    if ctx.family_dir and ctx.fs and ctx.fs.isfile(util.join(ctx.family_dir, "platform_macros.yaml")) then
        return ctx.family_dir
    end
    return util.dirname(pdir)
end

local function load_macros(ctx)
    local full = util.join(family_dir_for(ctx), "platform_macros.yaml")
    local txt = ctx.fs and ctx.fs.read(full) or nil
    if not txt then
        error("E_PORT_MISSING_DATA_YAML: failed to read " .. tostring(full))
    end
    return yaml.parse(txt) or {}
end

local function lookup_by_os(tbl, osName)
    if type(tbl) ~= "table" then return "" end
    if tbl[osName] ~= nil then return tbl[osName] end
    return tbl.default or ""
end

local function formal_abi_for(ctx, macros)
    local defs = macros.abi_defaults or {}
    local tgt = ctx.target_facts or {}
    local osName = tgt.os or defs.default_os
    local libc = tgt.libc or lookup_by_os(defs.libc_by_os, osName)
    local abi = { os = osName, arch = tgt.arch or defs.default_arch, libc = libc }
    if libc == lookup_by_os(defs.libc_by_os, defs.default_os) and defs.min_glibc then
        abi.min_glibc = defs.min_glibc
    end
    return abi
end

local function atom_key_from_ctx(ctx)
    local raw = tostring(ctx.port_id or ctx.name or "")
    local leaf = raw:match("([^/]+)$")
    if not leaf or leaf == "" then
        error("E_PORT_MISSING_DATA_YAML: cannot derive atom name from port id '" .. raw .. "'")
    end
    return leaf
end

local function export_lib_metadata(ctx, atomic, prof, macros, opts)
    local isShared = opts.shared == true
    local verInfo = atomic.parse_semver(opts.version or ctx.version or macros.version)
    local sover = tostring(opts.soversion or (macros.abi_defaults and macros.abi_defaults.soversion))
    local names = atomic.shared_lib_names(opts.lib_name, verInfo.version, sover, prof.os)
    ctx.fs.mkdirs(util.join(ctx.prefix, "include"))
    local loc = isShared and ((prof.os == "windows") and ("bin/" .. names.real) or ("lib/" .. names.real))
        or ("lib/" .. names.static)
    atomic.write_cmake_config({
        prefix = ctx.prefix,
        package = opts.cmake_package,
        target = opts.cmake_target,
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
        scope = "store",
        portable = true,
        includes = incs,
        libdirs = { util.join(ctx.prefix, "lib") },
        libs = { opts.lib_name },
        linkage = isShared and "shared" or "static",
        cmake_dirs = { util.join(ctx.prefix, "lib", "cmake", opts.cmake_package) },
        pkgconfig_dirs = { util.join(ctx.prefix, "lib", "pkgconfig") },
    }
end

function M.headers()
    return {
        resolve_inputs = function(ctx)
            local macros = load_macros(ctx)
            local src = macros.source or {}
            return { version = ctx.version or macros.version, url = src.url, sha256 = src.sha256 }
        end,
        build = function(ctx)
            local macros = load_macros(ctx)
            local depsCfg = macros.deps or {}
            local hdrCfg = macros.headers or {}
            local recipe = ctx.use(depsCfg.recipe)
            local atomic = recipe.atomic
            local ver = tostring(ctx.version or macros.version)
            atomic.check_version_range(ctx.name, ver, macros.version_min, macros.version_max)
            local src = recipe.acquire_source(ctx)
            local incDir = util.join(ctx.prefix, "include")
            ctx.fs.mkdirs(incDir)
            local srcH = util.join(src, hdrCfg.source_header)
            assert(ctx.fs.isfile(srcH), "libb2/headers: missing " .. tostring(srcH))
            ctx.fs.copy(srcH, util.join(incDir, hdrCfg.install_header))
            local lic = util.join(src, hdrCfg.license_src)
            if ctx.fs.isfile(lic) then
                local licDst = util.join(ctx.prefix, hdrCfg.license_dst)
                ctx.fs.mkdirs(util.dirname(licDst))
                ctx.fs.copy(lic, licDst)
            end
            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = hdrCfg.cmake_package,
                target = hdrCfg.cmake_target,
                version = ver,
                kind = "INTERFACE",
                artifact_key = ctx.key,
            })
            atomic.write_pc({
                prefix = ctx.prefix,
                name = hdrCfg.pc_name,
                description = hdrCfg.pc_description,
                version = ver,
                libs = {},
            })
            return {
                scope = "store",
                portable = true,
                includes = { incDir },
                cmake_dirs = { util.join(ctx.prefix, "lib", "cmake", hdrCfg.cmake_package) },
                pkgconfig_dirs = { util.join(ctx.prefix, "lib", "pkgconfig") },
                exports_link_artifacts = false,
            }
        end,
        formal_install = function(ctx)
            local macros = load_macros(ctx)
            local depsCfg = macros.deps or {}
            local hdrCfg = macros.headers or {}
            local src = macros.source or {}
            ctx.use(depsCfg.recipe)
            ctx.use(depsCfg.http_tar)
            ctx.sim:fetch_source(src.url, src.sha256, {
                cached = (not (ctx.faults and ctx.faults.network_down)),
            })
            local incDir = util.join(ctx.prefix, "include")
            ctx.fs.mkdirs(incDir)
            ctx.fs.write(util.join(incDir, hdrCfg.install_header), tostring(hdrCfg.formal_stub or ""))
            ctx.intent.record("source.extract", "include/" .. tostring(hdrCfg.install_header), {
                version = ctx.version or macros.version,
                sha256 = src.sha256,
            }, "ok")
            return {
                scope = "store",
                portable = true,
                includes = { util.join(ctx.final_prefix, "include") },
                exports_link_artifacts = false,
            }
        end,
    }
end

function M.atom()
    local function resolve_atom_spec(ctx)
        local macros = load_macros(ctx)
        local atomName = atom_key_from_ctx(ctx)
        local spec = macros.atoms and macros.atoms[atomName]
        if type(spec) ~= "table" then
            error("E_PORT_MISSING_DATA_YAML: atom '" .. atomName .. "' missing from platform_macros.yaml")
        end
        return macros, atomName, spec
    end

    return {
        resolve_inputs = function(ctx)
            local macros, atomName, spec = resolve_atom_spec(ctx)
            local src = macros.source or {}
            return { version = ctx.version or macros.version, url = src.url, sha256 = src.sha256, atom = atomName, sources = spec.sources }
        end,
        build = function(ctx)
            local macros, atomName, spec = resolve_atom_spec(ctx)
            local depsCfg = macros.deps or {}
            local hdrCfg = macros.headers or {}
            local cfgH = macros.config_h or {}
            local recipe = ctx.use(depsCfg.recipe)
            local tc = ctx.use(depsCfg.c_toolchain)
            local atomic = recipe.atomic
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or macros.version)
            atomic.check_version_range(ctx.name, ver, macros.version_min, macros.version_max)
            local isShared = ctx.active_features and ctx.active_features.shared == true

            local src = recipe.acquire_source(ctx)
            local hdrDep = assert(ctx.dep(depsCfg.headers), "missing " .. tostring(depsCfg.headers))
            local hdrInc = (hdrDep.includes and hdrDep.includes[1]) or util.join(hdrDep.prefix, "include")

            local genInc = util.join(ctx.build_dir, "gen_inc")
            local resolvedMacros = atomic.resolve_platform_macros(cfgH.macros or {}, prof)
            atomic.render_config_h({
                output = util.join(genInc, cfgH.filename),
                guard = cfgH.guard,
                macros = resolvedMacros,
            })

            local sources = {}
            for _, rel in ipairs(spec.sources or {}) do
                local p = util.join(src, rel)
                assert(ctx.fs.isfile(p), "libb2/" .. atomName .. ": missing source " .. p)
                sources[#sources + 1] = p
            end

            local linkLibs, depKeys = {}, {}
            local findDeps = {
                { package = hdrCfg.cmake_package, key = hdrDep.key, target = hdrCfg.cmake_target },
            }
            local linkTargets = { hdrCfg.cmake_target }
            local pcRequires = { hdrCfg.pc_name }
            for _, depSpec in ipairs(spec.atom_deps or {}) do
                local d = assert(ctx.dep(depSpec.id), "missing dependency " .. depSpec.id)
                local lp = assert(atomic.find_dep_lib(d, { depSpec.lib }, { fs = ctx.fs }), "missing library for " .. depSpec.id)
                linkLibs[#linkLibs + 1] = lp
                depKeys[#depKeys + 1] = d.key
                findDeps[#findDeps + 1] = { package = depSpec.cmake_package, key = d.key, target = depSpec.cmake_target }
                linkTargets[#linkTargets + 1] = depSpec.cmake_target
                pcRequires[#pcRequires + 1] = depSpec.pc_name
            end

            local sover = tostring(macros.abi_defaults and macros.abi_defaults.soversion)
            atomic.build_atomic_lib(ctx, {
                lib_name = spec.lib_name,
                version = ver,
                soversion = sover,
                shared = isShared,
                languages = "C",
                sources = sources,
                include_dirs = { genInc, util.join(src, "src"), hdrInc },
                link_libs = linkLibs,
                dep_keys = depKeys,
            })

            return export_lib_metadata(ctx, atomic, prof, macros, {
                lib_name = spec.lib_name,
                cmake_package = spec.cmake_package,
                cmake_target = spec.cmake_target,
                pc_name = spec.pc_name,
                pc_description = spec.pc_description,
                pc_requires = pcRequires,
                version = ver,
                soversion = sover,
                shared = isShared,
                hdr_inc = hdrInc,
                find_deps = findDeps,
                link_libraries = linkTargets,
            })
        end,
        formal_install = function(ctx)
            local macros, atomName, spec = resolve_atom_spec(ctx)
            local depsCfg = macros.deps or {}
            local src = macros.source or {}
            local art = macros.artifacts or {}
            local defs = macros.abi_defaults or {}
            ctx.use(depsCfg.recipe)
            ctx.use(depsCfg.c_toolchain)
            ctx.use(depsCfg.cc)
            ctx.use(depsCfg.http_tar)
            local hdrDep = assert(ctx.dep(depsCfg.headers), "E_UNDECLARED_PLUGIN_DEPENDENCY: missing " .. tostring(depsCfg.headers))
            for _, depSpec in ipairs(spec.atom_deps or {}) do
                assert(ctx.dep(depSpec.id), "E_UNDECLARED_PLUGIN_DEPENDENCY: missing " .. tostring(depSpec.id))
            end
            ctx.sim:fetch_source(src.url, src.sha256, {
                cached = (not (ctx.faults and ctx.faults.network_down)),
            })
            local isShared = ctx.active_features and ctx.active_features.shared == true
            local osName = (ctx.target_facts and ctx.target_facts.os) or defs.default_os
            local libPrefix = lookup_by_os(art.static_lib_prefix_by_os, osName)
            local libExt = isShared and lookup_by_os(art.shared_lib_ext_by_os, osName) or lookup_by_os(art.static_lib_ext_by_os, osName)
            local libFile = libPrefix .. spec.lib_name .. libExt
            local libDir = util.join(ctx.prefix, "lib")
            ctx.fs.mkdirs(libDir)
            ctx.fs.write(util.join(libDir, libFile), isShared and tostring(art.formal_shared_marker) or (tostring(art.formal_archive_header) .. "-- formal atom: " .. atomName .. "\n"))
            ctx.intent.record("atomic.compile", "lib/" .. libFile, {
                atom = atomName,
                sources = spec.sources or {},
                shared = isShared,
            }, "ok")
            return {
                scope = "store",
                portable = true,
                linkage = isShared and "shared" or "static",
                includes = util.deepcopy(hdrDep.includes or {}),
                libdirs = { util.join(ctx.final_prefix, "lib") },
                libs = { spec.lib_name },
                abi_requirements = formal_abi_for(ctx, macros),
            }
        end,
    }
end

function M.libb2()
    return {
        resolve_inputs = function(ctx)
            local macros = load_macros(ctx)
            return { mode = ctx.mode or "source", version = ctx.version or macros.version }
        end,
        build = function(ctx)
            local macros = load_macros(ctx)
            if ctx.mode and ctx.mode ~= "source" then
                if ctx.mode_def and type(ctx.mode_def.channel) == "table" and ctx.mode_def.channel.provider then
                    local ch = ctx.use(ctx.mode_def.channel.provider)
                    local installFn = ch.install or ch.install_pkg
                    return installFn(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
                end
                error("E_CHANNEL_UNCONFIGURED: mode '" .. tostring(ctx.mode) .. "' has no declared channel.provider")
            end
            local depsCfg = macros.deps or {}
            local hdrCfg = macros.headers or {}
            local asmCfg = macros.libb2 or {}
            local recipe = ctx.use(depsCfg.recipe)
            local tc = ctx.use(depsCfg.c_toolchain)
            local atomic = recipe.atomic
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or macros.version)
            local isShared = ctx.active_features and ctx.active_features.shared == true

            local hdrDep = assert(ctx.dep(depsCfg.headers), "missing " .. tostring(depsCfg.headers))
            local hdrInc = (hdrDep.includes and hdrDep.includes[1]) or util.join(hdrDep.prefix, "include")

            local archives = {}
            for _, sp in ipairs(asmCfg.atoms or {}) do
                local d = assert(ctx.dep(sp.id), "missing atomic dependency " .. sp.id)
                local arc = assert(atomic.find_dep_lib(d, { sp.lib }, { static_only = true, fs = ctx.fs }),
                    "missing static archive for " .. sp.id)
                archives[#archives + 1] = arc
            end

            local sover = tostring(macros.abi_defaults and macros.abi_defaults.soversion)
            atomic.assemble_library(ctx, {
                lib_name = asmCfg.lib_name,
                atom_archives = archives,
                shared = isShared,
                version = ver,
                soversion = sover,
                languages = "C",
            })

            return export_lib_metadata(ctx, atomic, prof, macros, {
                lib_name = asmCfg.lib_name,
                cmake_package = asmCfg.cmake_package,
                cmake_target = asmCfg.cmake_target,
                pc_name = asmCfg.pc_name,
                pc_description = asmCfg.pc_description,
                pc_requires = { hdrCfg.pc_name },
                version = ver,
                soversion = sover,
                shared = isShared,
                hdr_inc = hdrInc,
                find_deps = {
                    { package = hdrCfg.cmake_package, key = hdrDep.key, target = hdrCfg.cmake_target },
                },
                link_libraries = { hdrCfg.cmake_target },
            })
        end,
        formal_install = function(ctx)
            local macros = load_macros(ctx)
            local depsCfg = macros.deps or {}
            local asmCfg = macros.libb2 or {}
            local art = macros.artifacts or {}
            local defs = macros.abi_defaults or {}
            local mode = ctx.mode or "source"
            if mode ~= "source" then
                local chProv = ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider
                if chProv then ctx.use(chProv) end
                if ctx.faults and ctx.faults.host_pkg_drifted then
                    error("E_SYSTEM_PACKAGE_DRIFT: virtual host libb2 drifted/missing")
                end
                if ctx.mode_def and ctx.mode_def.mutates_host and ctx.target_facts and ctx.target_facts.allow_host_install == false then
                    error("E_HOST_MUTATION_FORBIDDEN: installing libb2 via " .. mode .. " requires --allow-host-install")
                end
                ctx.intent.record("channel.install", mode .. ":libb2", { mode = mode }, "ok")
                return { scope = "system", portable = false, actual_version = ctx.version or macros.version, libs = { asmCfg.lib_name } }
            end
            ctx.use(depsCfg.recipe)
            ctx.use(depsCfg.c_toolchain)
            ctx.use(depsCfg.cc)
            local hdrDep = assert(ctx.dep(depsCfg.headers), "E_UNDECLARED_PLUGIN_DEPENDENCY: missing " .. tostring(depsCfg.headers))
            for _, sp in ipairs(asmCfg.atoms or {}) do
                assert(ctx.dep(sp.id), "E_UNDECLARED_PLUGIN_DEPENDENCY: missing " .. tostring(sp.id))
            end
            local isShared = ctx.active_features and ctx.active_features.shared == true
            local osName = (ctx.target_facts and ctx.target_facts.os) or defs.default_os
            local libPrefix = lookup_by_os(art.static_lib_prefix_by_os, osName)
            local libExt = isShared and lookup_by_os(art.shared_lib_ext_by_os, osName) or lookup_by_os(art.static_lib_ext_by_os, osName)
            local libFile = libPrefix .. asmCfg.lib_name .. libExt
            local libDir = util.join(ctx.prefix, "lib")
            ctx.fs.mkdirs(libDir)
            ctx.fs.write(util.join(libDir, libFile), isShared and tostring(art.formal_shared_marker) or tostring(art.formal_archive_header))
            ctx.intent.record("atomic.assemble", "lib/" .. libFile, { atoms = #(asmCfg.atoms or {}), shared = isShared }, "ok")
            return {
                scope = "store",
                portable = true,
                linkage = isShared and "shared" or "static",
                includes = util.deepcopy(hdrDep.includes or {}),
                libdirs = { util.join(ctx.final_prefix, "lib") },
                libs = { asmCfg.lib_name },
                abi_requirements = formal_abi_for(ctx, macros),
            }
        end,
    }
end

function M.meta()
    return {
        resolve_inputs = function(ctx)
            local macros = load_macros(ctx)
            return { mode = ctx.mode or "source", version = ctx.version or macros.version }
        end,
        build = function(ctx)
            local macros = load_macros(ctx)
            local depsCfg = macros.deps or {}
            local umb = macros.umbrella or {}
            local cmDir = util.join(ctx.prefix, "lib", "cmake", umb.cmake_package)
            ctx.fs.mkdirs(cmDir)
            local lines = {
                "# Generated zero-recompile meta umbrella for " .. tostring(macros.family),
                "get_property(_gcpkg_meta GLOBAL PROPERTY " .. tostring(umb.guard_prop) .. ")",
                'if(DEFINED _gcpkg_meta AND NOT "${_gcpkg_meta}" STREQUAL "' .. tostring(ctx.key or "") .. '")',
                '  message(FATAL_ERROR "gcpkg: conflicting meta slot keys")',
                "endif()",
                'set_property(GLOBAL PROPERTY ' .. tostring(umb.guard_prop) .. ' "' .. tostring(ctx.key or "") .. '")',
            }
            for _, e in ipairs(umb.members or {}) do
                local d = ctx.dep(e.id)
                if d and d.key then
                    lines[#lines + 1] = string.format(
                        'find_package(%s CONFIG REQUIRED PATHS "${CMAKE_CURRENT_LIST_DIR}/../../../../%s/lib/cmake/%s" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH)',
                        e.pkg, d.key, e.pkg
                    )
                end
            end
            ctx.fs.write(util.join(cmDir, umb.cmake_config_file), table.concat(lines, "\n") .. "\n")
            local lib = ctx.dep(depsCfg.libb2)
            local hdr = ctx.dep(depsCfg.headers)
            local incs = {}
            if lib then for _, d in ipairs(lib.includes or {}) do incs[#incs + 1] = d end end
            if hdr then for _, d in ipairs(hdr.includes or {}) do incs[#incs + 1] = d end end
            return {
                scope = "store",
                portable = true,
                meta = true,
                includes = util.uniq(incs),
                libdirs = lib and lib.libdirs or {},
                libs = lib and lib.libs or {},
                linkage = lib and lib.linkage or nil,
                cmake_dirs = { cmDir },
                pkgconfig_dirs = lib and lib.pkgconfig_dirs or {},
            }
        end,
        formal_install = function(ctx)
            local macros = load_macros(ctx)
            local depsCfg = macros.deps or {}
            local umb = macros.umbrella or {}
            local cmDir = util.join(ctx.prefix, "lib", "cmake", umb.cmake_package)
            ctx.fs.mkdirs(cmDir)
            ctx.fs.write(util.join(cmDir, umb.cmake_config_file), "# formal meta umbrella for " .. tostring(macros.family) .. "\n")
            local lib = ctx.dep(depsCfg.libb2)
            local hdr = ctx.dep(depsCfg.headers)
            ctx.intent.record("meta.forward", depsCfg.libb2, { has_lib = (lib ~= nil), has_hdr = (hdr ~= nil) }, "ok")
            return {
                scope = "store",
                portable = true,
                meta = true,
                includes = util.deepcopy((hdr and hdr.includes) or {}),
                libdirs = util.deepcopy((lib and lib.libdirs) or {}),
                libs = util.deepcopy((lib and lib.libs) or {}),
                cmake_dirs = { util.join(ctx.final_prefix or ctx.prefix, "lib", "cmake", umb.cmake_package) },
            }
        end,
    }
end

return M
