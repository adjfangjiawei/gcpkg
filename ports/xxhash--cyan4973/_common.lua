-- Pure behavior-only atomic build factory & §7.0.4 patch splitter for ports/xxhash--cyan4973/* (ZERO static values in Lua!)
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

local function read_family_yaml(ctx, rel)
    local full = util.join(family_dir_for(ctx), rel)
    local txt = ctx.fs and ctx.fs.read(full) or nil
    if not txt then
        error("E_PORT_MISSING_DATA_YAML: failed to read " .. tostring(full))
    end
    return yaml.parse(txt) or {}
end

local function load_macros(ctx)
    return read_family_yaml(ctx, "platform_macros.yaml")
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
            for _, h in ipairs(hdrCfg.files or {}) do
                local p = util.join(src, h)
                if ctx.fs.isfile(p) then ctx.fs.copy(p, util.join(incDir, h)) end
            end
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
            for _, h in ipairs(hdrCfg.files or {}) do
                ctx.fs.write(util.join(incDir, h), tostring(hdrCfg.formal_stub or ""))
            end
            ctx.intent.record("source.extract", "include", { files = hdrCfg.files or {}, sha256 = src.sha256 }, "ok")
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
            return { version = ctx.version or macros.version, url = src.url, sha256 = src.sha256, atom = atomName, defines = spec.defines }
        end,
        build = function(ctx)
            local macros, atomName, spec = resolve_atom_spec(ctx)
            local depsCfg = macros.deps or {}
            local hdrCfg = macros.headers or {}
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

            local workSrc = util.join(ctx.build_dir, "patched_src")
            ctx.fs.mkdirs(workSrc)

            local sources, incDirs, defines = {}, {}, {}
            for _, d in ipairs(spec.defines or {}) do defines[#defines + 1] = d end

            if spec.use_patched_xxhash then
                local patchDoc = read_family_yaml(ctx, macros.files.split_patch)
                local srcH = util.join(src, patchDoc.source_file)
                local dstH = util.join(workSrc, patchDoc.source_file)
                atomic.patch_file_anchors(srcH, dstH, patchDoc.rules or {}, { port = ctx.name })
                for _, extraF in ipairs(patchDoc.extra_copy_files or {}) do
                    local ep = util.join(src, extraF)
                    if ctx.fs.isfile(ep) then ctx.fs.copy(ep, util.join(workSrc, extraF)) end
                end
                local tuPath = util.join(workSrc, atomName .. ".c")
                ctx.fs.write(tuPath, table.concat(patchDoc.tu_lines or {}, "\n") .. "\n")
                sources[#sources + 1] = tuPath
                incDirs[#incDirs + 1] = workSrc
                incDirs[#incDirs + 1] = hdrInc
            else
                for _, rel in ipairs(spec.sources or {}) do
                    sources[#sources + 1] = util.join(src, rel)
                end
                incDirs[#incDirs + 1] = hdrInc
                incDirs[#incDirs + 1] = src
            end

            if isShared and prof.os == "windows" and macros.cflags and macros.cflags.windows_shared_define then
                defines[#defines + 1] = macros.cflags.windows_shared_define
            end
            local cflags = {}
            if prof.os ~= "windows" then
                for _, f in ipairs((macros.cflags and macros.cflags.posix) or {}) do cflags[#cflags + 1] = f end
            end

            local sover = tostring(macros.abi_defaults and macros.abi_defaults.soversion)
            atomic.build_atomic_lib(ctx, {
                lib_name = spec.lib_name,
                version = ver,
                soversion = sover,
                shared = isShared,
                languages = "C",
                sources = sources,
                include_dirs = incDirs,
                defines = defines,
                cflags = cflags,
            })

            return export_lib_metadata(ctx, atomic, prof, macros, {
                lib_name = spec.lib_name,
                cmake_package = spec.cmake_package,
                cmake_target = spec.cmake_target,
                pc_name = spec.pc_name,
                pc_description = spec.pc_description,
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
            if spec.use_patched_xxhash then
                read_family_yaml(ctx, macros.files.split_patch)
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
                patched = (spec.use_patched_xxhash == true),
                defines = spec.defines or {},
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

function M.libxxhash()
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
            local asmCfg = macros.libxxhash or {}
            local recipe = ctx.use(depsCfg.recipe)
            local tc = ctx.use(depsCfg.c_toolchain)
            local atomic = recipe.atomic
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or macros.version)
            local isShared = ctx.active_features and ctx.active_features.shared == true

            local hdrDep = assert(ctx.dep(depsCfg.headers), "missing " .. tostring(depsCfg.headers))
            local hdrInc = (hdrDep.includes and hdrDep.includes[1]) or util.join(hdrDep.prefix, "include")

            local atomSpecs = util.deepcopy(asmCfg.base_atoms or {})
            if ctx.active_features and ctx.active_features.dispatch and asmCfg.dispatch_atom then
                atomSpecs[#atomSpecs + 1] = asmCfg.dispatch_atom
            end
            local archives = {}
            for _, sp in ipairs(atomSpecs) do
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
            local asmCfg = macros.libxxhash or {}
            local art = macros.artifacts or {}
            local defs = macros.abi_defaults or {}
            local mode = ctx.mode or "source"
            if mode ~= "source" then
                local chProv = ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider
                if chProv then ctx.use(chProv) end
                if ctx.faults and ctx.faults.host_pkg_drifted then
                    error("E_SYSTEM_PACKAGE_DRIFT: virtual host libxxhash drifted/missing")
                end
                if ctx.mode_def and ctx.mode_def.mutates_host and ctx.target_facts and ctx.target_facts.allow_host_install == false then
                    error("E_HOST_MUTATION_FORBIDDEN: installing libxxhash via " .. mode .. " requires --allow-host-install")
                end
                ctx.intent.record("channel.install", mode .. ":libxxhash", { mode = mode }, "ok")
                return { scope = "system", portable = false, actual_version = ctx.version or macros.version, libs = { asmCfg.lib_name } }
            end
            ctx.use(depsCfg.recipe)
            ctx.use(depsCfg.c_toolchain)
            ctx.use(depsCfg.cc)
            local hdrDep = assert(ctx.dep(depsCfg.headers), "E_UNDECLARED_PLUGIN_DEPENDENCY: missing " .. tostring(depsCfg.headers))
            for _, sp in ipairs(asmCfg.base_atoms or {}) do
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
            ctx.intent.record("atomic.assemble", "lib/" .. libFile, { atoms = #(asmCfg.base_atoms or {}), shared = isShared }, "ok")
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

function M.cli()
    return {
        resolve_inputs = function(ctx)
            local macros = load_macros(ctx)
            local src = macros.source or {}
            return { mode = ctx.mode or "source", version = ctx.version or macros.version, url = src.url, sha256 = src.sha256 }
        end,
        build = function(ctx)
            local macros = load_macros(ctx)
            local depsCfg = macros.deps or {}
            local cliCfg = macros.cli or {}
            local asmCfg = macros.libxxhash or {}
            if ctx.mode and ctx.mode ~= "source" then
                local ext = ctx.use(depsCfg.external_channel)
                return ext.bind_external(ctx, ctx.mode_def and ctx.mode_def.probe or {})
            end
            local recipe = ctx.use(depsCfg.recipe)
            local tc = ctx.use(depsCfg.c_toolchain)
            local atomic = recipe.atomic
            local prof = tc.target_profile(ctx.target_facts)
            local src = recipe.acquire_source(ctx)
            local cliDir = util.join(src, cliCfg.cli_subdir)
            local sources = atomic.collect_files(cliDir, { cliCfg.source_pattern })
            assert(#sources > 0, "xxhash/cli: no CLI sources found in " .. cliDir)
            local hdrDep = assert(ctx.dep(depsCfg.headers), "missing " .. tostring(depsCfg.headers))
            local libDep = assert(ctx.dep(depsCfg.libxxhash), "missing " .. tostring(depsCfg.libxxhash))
            local libPath = assert(atomic.find_dep_lib(libDep, { asmCfg.lib_name }, { fs = ctx.fs }), "missing libxxhash library")
            local hdrInc = (hdrDep.includes and hdrDep.includes[1]) or util.join(hdrDep.prefix, "include")
            local res = atomic.build_atomic_exe(ctx, {
                exe_name = cliCfg.exe_name,
                languages = "C",
                sources = sources,
                include_dirs = { cliDir, hdrInc },
                link_libs = { libPath },
                dep_keys = { libDep.key },
            })
            local binDir = util.join(ctx.prefix, "bin")
            local finalBinDir = util.join(ctx.final_prefix or ctx.prefix, "bin")
            local exeExt = lookup_by_os((macros.artifacts or {}).exe_ext_by_os, prof.os)
            local mainExe = cliCfg.exe_name .. exeExt
            local binMap = { [cliCfg.exe_name] = util.join(finalBinDir, mainExe) }
            if prof.os ~= "windows" then
                for _, alias in ipairs(cliCfg.aliases or {}) do
                    local dst = util.join(binDir, alias)
                    if not ctx.fs.is_symlink(dst) and not ctx.fs.isfile(dst) then
                        pcall(ctx.fs.symlink, mainExe, dst)
                    end
                    binMap[alias] = util.join(finalBinDir, alias)
                end
            end
            res.binaries = { finalBinDir }
            res.bin_map = binMap
            return res
        end,
        formal_install = function(ctx)
            local macros = load_macros(ctx)
            local depsCfg = macros.deps or {}
            local cliCfg = macros.cli or {}
            local art = macros.artifacts or {}
            local defs = macros.abi_defaults or {}
            local src = macros.source or {}
            local osName = (ctx.target_facts and ctx.target_facts.os) or defs.default_os
            local exeExt = lookup_by_os(art.exe_ext_by_os, osName)
            local mainExe = cliCfg.exe_name .. exeExt
            local binDir = util.join(ctx.prefix, "bin")
            local finalBinDir = util.join(ctx.final_prefix, "bin")
            ctx.fs.mkdirs(binDir)
            if ctx.mode == "external" then
                ctx.use(depsCfg.external_channel)
                if ctx.faults and ctx.faults.host_pkg_drifted then
                    error("E_EXTERNAL_TOOL_MISSING: formal xxhsum missing")
                end
                ctx.fs.write(util.join(binDir, mainExe), "#!/bin/sh\nexec '" .. tostring(cliCfg.virtual_host_bin) .. "' \"$@\"\n")
                ctx.intent.record("external.bind", cliCfg.virtual_host_bin, { os = osName }, "ok")
                return { scope = "system", portable = false, actual_version = ctx.version or macros.version, binaries = { finalBinDir }, bin_map = { [cliCfg.exe_name] = util.join(finalBinDir, mainExe) } }
            end
            ctx.use(depsCfg.recipe)
            ctx.use(depsCfg.c_toolchain)
            ctx.use(depsCfg.cc)
            ctx.use(depsCfg.http_tar)
            assert(ctx.dep(depsCfg.headers), "E_UNDECLARED_PLUGIN_DEPENDENCY: missing headers")
            assert(ctx.dep(depsCfg.libxxhash), "E_UNDECLARED_PLUGIN_DEPENDENCY: missing libxxhash")
            ctx.sim:fetch_source(src.url, src.sha256, {
                cached = (not (ctx.faults and ctx.faults.network_down)),
            })
            ctx.fs.write(util.join(binDir, mainExe), tostring(art.formal_exe_marker or ""))
            ctx.intent.record("atomic.link_exe", "bin/" .. mainExe, { version = ctx.version or macros.version }, "ok")
            return {
                scope = "store",
                portable = true,
                binaries = { finalBinDir },
                bin_map = { [cliCfg.exe_name] = util.join(finalBinDir, mainExe) },
                exports_link_artifacts = false,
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
            local lib = ctx.dep(depsCfg.libxxhash)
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
            local lib = ctx.dep(depsCfg.libxxhash)
            local hdr = ctx.dep(depsCfg.headers)
            ctx.intent.record("meta.forward", depsCfg.libxxhash, { has_lib = (lib ~= nil), has_hdr = (hdr ~= nil) }, "ok")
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
