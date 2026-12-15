-- ports/7zip--ip7zip/_common.lua
-- Pure behavior-only atomic build engine for ip7z/7zip (ZERO static values in Lua!).
-- ALL static facts, version ranges, URLs, SHA-256 digests, dependency IDs, source lists,
-- header decoupling patches, and C bridges are loaded dynamically from:
--   - platform_macros.yaml
--   - atoms.yaml
--   - patches/header_patches.yaml
--   - patches/*.c
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local M = {}

local _yamlCache = {}
local _cachedFamilyDir = nil

local function family_dir_for(ctx)
    if _cachedFamilyDir then return _cachedFamilyDir end
    local pdir = ctx.port_dir or "."
    if ctx.fs and ctx.fs.isfile(util.join(pdir, "platform_macros.yaml")) then
        _cachedFamilyDir = pdir
        return pdir
    end
    if ctx.family_dir and ctx.fs and ctx.fs.isfile(util.join(ctx.family_dir, "platform_macros.yaml")) then
        _cachedFamilyDir = ctx.family_dir
        return ctx.family_dir
    end
    _cachedFamilyDir = util.dirname(pdir)
    return _cachedFamilyDir
end

local function read_family_yaml(ctx, relPath)
    local full = util.join(family_dir_for(ctx), relPath)
    local cached = _yamlCache[full]
    if cached ~= nil then return cached end
    local txt = ctx.fs and ctx.fs.read(full) or nil
    if not txt then
        error("E_PORT_MISSING_DATA_YAML: failed to read " .. tostring(full))
    end
    local parsed = yaml.parse(txt) or {}
    _yamlCache[full] = parsed
    return parsed
end

local function load_macros(ctx)
    return read_family_yaml(ctx, "platform_macros.yaml")
end

local function load_atoms(ctx, macros)
    local rel = assert((macros.files and macros.files.atoms), "platform_macros.yaml missing files.atoms")
    return read_family_yaml(ctx, rel)
end

local function load_header_patches(ctx, macros)
    local rel = assert((macros.files and macros.files.header_patches), "platform_macros.yaml missing files.header_patches")
    return read_family_yaml(ctx, rel)
end

local function lookup_by_os(tbl, osName)
    if type(tbl) ~= "table" then return "" end
    if tbl[osName] ~= nil then return tbl[osName] end
    return tbl.default or ""
end

local function resolve_defines(ctx, macros, extra)
    local defs = {}
    local function push(list)
        for _, d in ipairs(list or {}) do defs[#defs + 1] = d end
    end
    local d = macros.defines or {}
    push(d.base)
    local osName = (ctx.target_facts and ctx.target_facts.os) or (macros.abi_defaults and macros.abi_defaults.default_os)
    if d[osName] then
        push(d[osName])
    else
        push(d.posix)
    end
    push(extra)
    return defs
end

local function resolve_cflags(ctx, macros, extra)
    local out = {}
    local function push(list)
        for _, f in ipairs(list or {}) do out[#out + 1] = f end
    end
    local c = macros.cflags or {}
    local osName = (ctx.target_facts and ctx.target_facts.os) or (macros.abi_defaults and macros.abi_defaults.default_os)
    if c[osName] then
        push(c[osName])
    else
        push(c.posix)
    end
    push(extra)
    return out
end

local function append_source_header_dirs(incDirs, cfgIncludes, relSources)
    local cfgRoot = cfgIncludes and cfgIncludes[1] or nil
    if not cfgRoot or cfgRoot == "" then return end
    for _, rel in ipairs(relSources or {}) do
        local d = util.dirname(tostring(rel):gsub("\\", "/"))
        if d and d ~= "" and d ~= "." then
            incDirs[#incDirs + 1] = util.join(cfgRoot, d)
        end
    end
end

local function formal_abi_for(ctx, macros, isCxx)
    local defs = macros.abi_defaults or {}
    local tgt = ctx.target_facts or {}
    local osName = tgt.os or defs.default_os
    local libc = tgt.libc or lookup_by_os(defs.libc_by_os, osName)
    local abi = {
        os = osName,
        arch = tgt.arch or defs.default_arch,
        libc = libc,
    }
    if libc == lookup_by_os(defs.libc_by_os, defs.default_os) and defs.min_glibc then
        abi.min_glibc = defs.min_glibc
    end
    if isCxx then
        local stdlib = tgt.stdlib or lookup_by_os(defs.stdlib_by_os, osName)
        abi.stdlib = stdlib
        if stdlib == lookup_by_os(defs.stdlib_by_os, defs.default_os) then
            abi.min_glibcxx = defs.min_glibcxx
            abi.cxx11_abi = defs.cxx11_abi
        end
    end
    return abi
end

local function collect_ctx_deps(ctx)
    if type(ctx.all_deps) == "function" then
        return ctx.all_deps() or {}
    end
    if type(ctx.deps) == "function" then
        return ctx.deps() or {}
    end
    return {}
end

local function apply_header_patches(ctx, atomic, incDir, macros)
    local pDoc = load_header_patches(ctx, macros)
    local tags = {}
    for _, entry in ipairs(pDoc.patches or {}) do
        local pFile = util.join(incDir, entry.file)
        atomic.patch_file_anchors(pFile, pFile, entry.rules or {}, { port = ctx.name, fs = ctx.fs })
        tags[#tags + 1] = entry.record_tag or entry.file
    end
    return tags
end

local function atom_key_from_ctx(ctx)
    local raw = tostring(ctx.port_id or ctx.name or "")
    local leaf = raw:match("([^/]+)$")
    if not leaf or leaf == "" then
        error("E_PORT_MISSING_DATA_YAML: cannot derive atom name from port id '" .. raw .. "'")
    end
    return leaf
end

function M.config()
    return {
        resolve_inputs = function(ctx)
            local macros = load_macros(ctx)
            local src = macros.source or {}
            return { version = ctx.version or macros.version, url = src.url, sha256 = src.sha256 }
        end,
        build = function(ctx)
            local macros = load_macros(ctx)
            local deps = macros.deps or {}
            local src = macros.source or {}
            local art = macros.artifacts or {}
            local recipe = ctx.use(deps.recipe)
            local atomic = recipe.atomic
            local ver = tostring(ctx.version or macros.version)
            atomic.check_version_range(ctx.name, ver, macros.version_min, macros.version_max)
            local srcDir = recipe.acquire_source(ctx, {
                url = src.url,
                sha256 = src.sha256,
                strip = src.strip,
                extract_paths = src.config_extract_paths,
            })
            local incDir = util.join(ctx.prefix, "include", art.include_subdir)
            ctx.fs.mkdirs(incDir)
            local incList = { incDir }
            for _, sub in ipairs(art.header_subdirs or {}) do
                ctx.fs.copy_tree(util.join(srcDir, sub), util.join(incDir, sub))
                incList[#incList + 1] = util.join(incDir, sub)
            end
            apply_header_patches(ctx, atomic, incDir, macros)
            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = art.cmake_config_pkg,
                target = art.cmake_config_target,
                version = ver,
                kind = "INTERFACE",
                artifact_key = ctx.key,
            })
            atomic.write_pc({
                prefix = ctx.prefix,
                name = art.pc_config_name,
                file = art.pc_config_name,
                description = art.config_description,
                version = ver,
                libs = {},
            })
            return {
                scope = "store",
                portable = true,
                includes = incList,
                cmake_package = art.cmake_config_pkg,
                cmake_target = art.cmake_config_target,
                pc_name = art.pc_config_name,
            }
        end,
        formal_install = function(ctx)
            local macros = load_macros(ctx)
            local depsCfg = macros.deps or {}
            local src = macros.source or {}
            local art = macros.artifacts or {}
            local pDoc = load_header_patches(ctx, macros)
            local ver = tostring(ctx.version or macros.version)
            ctx.use(depsCfg.recipe)
            ctx.use(depsCfg.http_tar)
            ctx.sim:fetch_source(src.url, src.sha256, {
                cached = (not (ctx.faults and ctx.faults.network_down)),
            })
            local incDir = util.join(ctx.prefix, "include", art.include_subdir)
            local finalInc = util.join(ctx.final_prefix, "include", art.include_subdir)
            local finalIncList = { finalInc }
            for _, sub in ipairs(art.header_subdirs or {}) do
                ctx.fs.mkdirs(util.join(incDir, sub))
                finalIncList[#finalIncList + 1] = util.join(finalInc, sub)
            end
            for _, stub in ipairs(art.formal_header_stubs or {}) do
                local dst = util.join(incDir, stub.path)
                ctx.fs.mkdirs(util.dirname(dst))
                ctx.fs.write(dst, stub.content)
            end
            local patchTags = {}
            for _, entry in ipairs(pDoc.patches or {}) do
                patchTags[#patchTags + 1] = entry.record_tag or entry.file
            end
            ctx.intent.record("source.extract", util.join("include", art.include_subdir), {
                version = ver,
                sha256 = src.sha256,
                patches = patchTags,
            }, "ok")
            return {
                scope = "store",
                portable = true,
                includes = finalIncList,
                cmake_package = art.cmake_config_pkg,
                cmake_target = art.cmake_config_target,
                pc_name = art.pc_config_name,
            }
        end,
    }
end

function M.atom()
    local function resolve_atom_spec(ctx)
        local macros = load_macros(ctx)
        local atomsDoc = load_atoms(ctx, macros)
        local atomName = atom_key_from_ctx(ctx)
        local spec = atomsDoc.atoms and atomsDoc.atoms[atomName]
        if type(spec) ~= "table" then
            error("E_PORT_MISSING_DATA_YAML: atom '" .. atomName .. "' missing from atoms.yaml")
        end
        return macros, atomName, spec
    end

    return {
        resolve_inputs = function(ctx)
            local macros, atomName, spec = resolve_atom_spec(ctx)
            local src = macros.source or {}
            return {
                version = ctx.version or macros.version,
                url = src.url,
                sha256 = src.sha256,
                atom = atomName,
                sources = spec.sources or {},
                bridge_file = spec.bridge_file,
            }
        end,
        build = function(ctx)
            local macros, atomName, spec = resolve_atom_spec(ctx)
            local depsCfg = macros.deps or {}
            local src = macros.source or {}
            local art = macros.artifacts or {}
            local recipe = ctx.use(depsCfg.recipe)
            local atomic = recipe.atomic
            local tc = ctx.use(depsCfg.c_toolchain)
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or macros.version)
            atomic.check_version_range(ctx.name, ver, macros.version_min, macros.version_max)

            local cfg = assert(ctx.dep(depsCfg.config), "E_UNDECLARED_PLUGIN_DEPENDENCY: missing " .. tostring(depsCfg.config))
            local incDirs = {}
            -- Place external dependency include dirs (e.g. libb2 <blake2.h>, xxHash <xxhash.h>)
            -- FIRST ahead of ANY 7zip/C dir (including sibling 7zip atoms that re-export cfg.includes!)
            -- so case-insensitive filesystems (NTFS/APFS/DrvFs) never shadow <blake2.h> with 7zip's C/Blake2.h!
            local familyPrefix = tostring(depsCfg.config or ""):match("^(.-/)[^/]+$") or ""
            local internalIncDirs, depLibs, depLibDirs = {}, {}, {}
            if cfg.includes and cfg.includes[1] then
                internalIncDirs[#internalIncDirs + 1] = cfg.includes[1]
            end
            for _, depId in ipairs(spec.deps or {}) do
                local d = ctx.dep(depId)
                if d then
                    local isInternal = (familyPrefix ~= "" and util.startswith(tostring(depId), familyPrefix))
                    local targetInc = isInternal and internalIncDirs or incDirs
                    for _, i in ipairs(d.includes or {}) do targetInc[#targetInc + 1] = i end
                    for _, l in ipairs(d.libdirs or {}) do depLibDirs[#depLibDirs + 1] = l end
                    for _, n in ipairs(d.libs or {}) do depLibs[#depLibs + 1] = n end
                end
            end
            for _, i in ipairs(internalIncDirs) do incDirs[#incDirs + 1] = i end
            for idx = 2, #(cfg.includes or {}) do
                incDirs[#incDirs + 1] = cfg.includes[idx]
            end

            local buildSources = {}
            if spec.bridge_file then
                local srcPath = util.join(family_dir_for(ctx), spec.bridge_file)
                local bCode = assert(ctx.fs.read(srcPath), "E_PORT_MISSING_DATA_YAML: missing bridge file " .. srcPath)
                local bDst = util.join(ctx.build_dir, atomName .. "_bridge.c")
                ctx.fs.mkdirs(ctx.build_dir)
                ctx.fs.write(bDst, bCode)
                buildSources = { bDst }
            else
                local srcDir = recipe.acquire_source(ctx, {
                    url = src.url,
                    sha256 = src.sha256,
                    strip = src.strip,
                    extract_paths = spec.sources,
                })
                for _, rel in ipairs(spec.sources or {}) do
                    buildSources[#buildSources + 1] = util.join(srcDir, rel)
                end
                append_source_header_dirs(incDirs, cfg.includes, spec.sources)
            end

            local libName = tostring(art.lib_prefix or "") .. atomName:gsub("%-", "_")
            atomic.build_atomic_lib(ctx, {
                lib_name = libName,
                languages = spec.lang,
                sources = buildSources,
                include_dirs = util.uniq(incDirs),
                link_dirs = util.uniq(depLibDirs),
                link_libs = util.uniq(depLibs),
                defines = resolve_defines(ctx, macros, spec.defines),
                cflags = resolve_cflags(ctx, macros, spec.cflags),
                allow_over_5_sources = (spec.allow_over_5_sources == true),
                shared = false,
                version = ver,
            })
            local libNames = atomic.shared_lib_names(libName, ver, ver:match("^(%d+)") or "0", prof.os)
            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = spec.cmake_package,
                target = spec.cmake_target,
                version = ver,
                kind = "STATIC",
                location = "lib/" .. libNames.static,
                artifact_key = ctx.key,
            })
            atomic.write_pc({
                prefix = ctx.prefix,
                name = spec.pc_name,
                file = spec.pc_name,
                description = spec.description,
                version = ver,
                libs = { "-l" .. libName },
            })
            return {
                scope = "store",
                portable = true,
                linkage = "static",
                includes = util.deepcopy(cfg.includes or {}),
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { libName },
                cmake_package = spec.cmake_package,
                cmake_target = spec.cmake_target,
                pc_name = spec.pc_name,
            }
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
            if not spec.bridge_file then
                ctx.use(depsCfg.http_tar)
            end
            if not ctx.dep(depsCfg.config) then
                error("E_UNDECLARED_PLUGIN_DEPENDENCY: atom '" .. atomName .. "' requires " .. tostring(depsCfg.config))
            end
            for _, depId in ipairs(spec.deps or {}) do
                if not ctx.dep(depId) then
                    error("E_UNDECLARED_PLUGIN_DEPENDENCY: atom '" .. atomName .. "' requires " .. tostring(depId))
                end
            end
            if spec.bridge_file then
                local bPath = util.join(family_dir_for(ctx), spec.bridge_file)
                if not ctx.fs.read(bPath) then
                    error("E_PORT_MISSING_DATA_YAML: bridge file missing: " .. bPath)
                end
            else
                ctx.sim:fetch_source(src.url, src.sha256, {
                    cached = (not (ctx.faults and ctx.faults.network_down)),
                })
            end
            local osName = (ctx.target_facts and ctx.target_facts.os) or defs.default_os
            local libName = tostring(art.lib_prefix or "") .. atomName:gsub("%-", "_")
            local libPrefix = lookup_by_os(art.static_lib_prefix_by_os, osName)
            local libExt = lookup_by_os(art.static_lib_ext_by_os, osName)
            local libFile = libPrefix .. libName .. libExt
            local libDir = util.join(ctx.prefix, "lib")
            ctx.fs.mkdirs(libDir)
            ctx.fs.write(util.join(libDir, libFile), tostring(art.formal_archive_header or "") .. "-- formal atom: " .. atomName .. "\n")
            local isCxx = (spec.lang == "CXX")
            ctx.intent.record("atomic.compile", "lib/" .. libFile, {
                atom = atomName,
                lang = spec.lang,
                source_count = spec.bridge_file and 1 or #(spec.sources or {}),
                bridge = (spec.bridge_file ~= nil),
            }, "ok")
            return {
                scope = "store",
                portable = true,
                linkage = "static",
                libdirs = { util.join(ctx.final_prefix, "lib") },
                libs = { libName },
                cmake_package = spec.cmake_package,
                cmake_target = spec.cmake_target,
                pc_name = spec.pc_name,
                abi_requirements = formal_abi_for(ctx, macros, isCxx),
            }
        end,
    }
end

function M.cli()
    return {
        resolve_inputs = function(ctx)
            local macros = load_macros(ctx)
            local atomsDoc = load_atoms(ctx, macros)
            local src = macros.source or {}
            local cliSpec = assert(atomsDoc.cli, "atoms.yaml missing cli section")
            return {
                version = ctx.version or macros.version,
                url = src.url,
                sha256 = src.sha256,
                sources = cliSpec.sources or {},
            }
        end,
        build = function(ctx)
            local macros = load_macros(ctx)
            local atomsDoc = load_atoms(ctx, macros)
            local depsCfg = macros.deps or {}
            local src = macros.source or {}
            local art = macros.artifacts or {}
            local defs = macros.abi_defaults or {}
            local cliSpec = assert(atomsDoc.cli, "atoms.yaml missing cli section")
            local recipe = ctx.use(depsCfg.recipe)
            local atomic = recipe.atomic
            local ver = tostring(ctx.version or macros.version)
            atomic.check_version_range(ctx.name, ver, macros.version_min, macros.version_max)
            local srcDir = recipe.acquire_source(ctx, {
                url = src.url,
                sha256 = src.sha256,
                strip = src.strip,
                extract_paths = cliSpec.sources,
            })
            local fullSources = {}
            for _, rel in ipairs(cliSpec.sources or {}) do
                fullSources[#fullSources + 1] = util.join(srcDir, rel)
            end
            local incDirs, libDirs, wholeArchiveLibs, linkLibs, depKeys = {}, {}, {}, {}, {}
            local cfg = ctx.dep(depsCfg.config)
            local libPref = tostring(art.lib_prefix or "")
            for _, d in ipairs(collect_ctx_deps(ctx)) do
                if d.key then depKeys[#depKeys + 1] = d.key end
                for _, i in ipairs(d.includes or {}) do incDirs[#incDirs + 1] = i end
                for _, l in ipairs(d.libdirs or {}) do libDirs[#libDirs + 1] = l end
                for _, n in ipairs(d.libs or {}) do
                    local arc = atomic.find_dep_lib(d, { n }, { static_only = true, fs = ctx.fs })
                    if arc and libPref ~= "" and tostring(n):sub(1, #libPref) == libPref then
                        wholeArchiveLibs[#wholeArchiveLibs + 1] = arc
                    else
                        linkLibs[#linkLibs + 1] = arc or n
                    end
                end
            end
            if cfg then
                append_source_header_dirs(incDirs, cfg.includes, cliSpec.sources)
            end
            local osName = (ctx.target_facts and ctx.target_facts.os) or defs.default_os
            for _, sl in ipairs((macros.system_libs or {})[osName] or {}) do
                linkLibs[#linkLibs + 1] = sl
            end
            local res = atomic.build_atomic_exe(ctx, {
                exe_name = art.exe_name,
                languages = cliSpec.lang,
                sources = fullSources,
                include_dirs = util.uniq(incDirs),
                link_dirs = util.uniq(libDirs),
                whole_archive_libs = util.uniq(wholeArchiveLibs),
                link_libs = util.uniq(linkLibs),
                dep_keys = util.uniq(depKeys),
                defines = resolve_defines(ctx, macros, cliSpec.defines),
                cflags = resolve_cflags(ctx, macros, cliSpec.cflags),
                allow_over_5_sources = (cliSpec.allow_over_5_sources == true),
                version = ver,
            })
            local binDir = util.join(ctx.prefix, "bin")
            local finalBinDir = util.join(ctx.final_prefix or ctx.prefix, "bin")
            local exeExt = lookup_by_os(art.exe_ext_by_os, osName)
            local mainExe = art.exe_name .. exeExt
            local mainPath = util.join(binDir, mainExe)
            local binMap = { [art.exe_name] = util.join(finalBinDir, mainExe) }
            for _, aliasName in ipairs(art.exe_aliases or {}) do
                local aliasExe = aliasName .. exeExt
                local aliasPath = util.join(binDir, aliasExe)
                if ctx.fs.isfile(mainPath) and not ctx.fs.exists(aliasPath) then
                    pcall(ctx.fs.symlink, mainExe, aliasPath)
                end
                binMap[aliasName] = util.join(finalBinDir, aliasExe)
            end
            res.binaries = { finalBinDir }
            res.bin_map = binMap
            return res
        end,
        formal_install = function(ctx)
            local macros = load_macros(ctx)
            local atomsDoc = load_atoms(ctx, macros)
            local depsCfg = macros.deps or {}
            local src = macros.source or {}
            local art = macros.artifacts or {}
            local defs = macros.abi_defaults or {}
            local cliSpec = assert(atomsDoc.cli, "atoms.yaml missing cli section")
            ctx.use(depsCfg.recipe)
            ctx.use(depsCfg.c_toolchain)
            ctx.use(depsCfg.cc)
            ctx.use(depsCfg.http_tar)
            if not ctx.dep(depsCfg.config) then
                error("E_UNDECLARED_PLUGIN_DEPENDENCY: cli requires " .. tostring(depsCfg.config))
            end
            ctx.sim:fetch_source(src.url, src.sha256, {
                cached = (not (ctx.faults and ctx.faults.network_down)),
            })
            local osName = (ctx.target_facts and ctx.target_facts.os) or defs.default_os
            local exeExt = lookup_by_os(art.exe_ext_by_os, osName)
            local binDir = util.join(ctx.prefix, "bin")
            local finalBinDir = util.join(ctx.final_prefix, "bin")
            ctx.fs.mkdirs(binDir)
            local mainExe = art.exe_name .. exeExt
            ctx.fs.write(util.join(binDir, mainExe), tostring(art.formal_exe_marker or ""))
            local binMap = { [art.exe_name] = util.join(finalBinDir, mainExe) }
            for _, aliasName in ipairs(art.exe_aliases or {}) do
                local aliasExe = aliasName .. exeExt
                ctx.fs.write(util.join(binDir, aliasExe), tostring(art.formal_exe_marker or ""))
                binMap[aliasName] = util.join(finalBinDir, aliasExe)
            end
            ctx.intent.record("atomic.link_exe", "bin/" .. mainExe, {
                version = ctx.version or macros.version,
                console_sources = #(cliSpec.sources or {}),
                linked_atoms = #(collect_ctx_deps(ctx)),
            }, "ok")
            return {
                scope = "store",
                portable = true,
                binaries = { finalBinDir },
                bin_map = binMap,
                exports_link_artifacts = false,
                abi_requirements = formal_abi_for(ctx, macros, cliSpec.lang == "CXX"),
            }
        end,
    }
end

function M.meta()
    return {
        resolve_inputs = function(ctx)
            local macros = load_macros(ctx)
            local src = macros.source or {}
            if ctx.mode == "source" then
                return { mode = "source", version = ctx.version or macros.version, url = src.url, sha256 = src.sha256 }
            end
            return { mode = ctx.mode or (ctx.doc and ctx.doc.default_mode), version = ctx.version or macros.version }
        end,
        build = function(ctx)
            local macros = load_macros(ctx)
            local depsCfg = macros.deps or {}
            local mode = ctx.mode or (ctx.doc and ctx.doc.default_mode)
            if mode == "external" then
                local ext = ctx.use(depsCfg.external_channel)
                local probe = (ctx.mode_def and ctx.mode_def.probe) or macros.external or {}
                return ext.bind_external(ctx, probe)
            end
            local chDef = macros.channels and macros.channels[mode]
            if chDef then
                local ch = ctx.use(chDef.plugin)
                local chSpec = (ctx.mode_def and ctx.mode_def.channel) or { package = chDef.package }
                return ch.install(ctx, chSpec)
            end
            if mode == "source" then
                local recipe = ctx.use(depsCfg.recipe)
                local res = recipe.meta({}).build(ctx)
                local cli = ctx.dep(depsCfg.cli)
                if cli then
                    res.binaries = util.deepcopy(cli.binaries or {})
                    res.bin_map = util.deepcopy(cli.bin_map or {})
                end
                res.scope = "store"
                res.portable = true
                return res
            end
            error("E_MODE_UNSUPPORTED: " .. tostring(ctx.name) .. " does not support mode '" .. tostring(mode) .. "'")
        end,
        formal_install = function(ctx)
            local macros = load_macros(ctx)
            local depsCfg = macros.deps or {}
            local art = macros.artifacts or {}
            local defs = macros.abi_defaults or {}
            local extCfg = macros.external or {}
            local mode = ctx.mode or (ctx.doc and ctx.doc.default_mode)
            local osName = (ctx.target_facts and ctx.target_facts.os) or defs.default_os
            local exeExt = lookup_by_os(art.exe_ext_by_os, osName)
            local ver = tostring(ctx.version or macros.version)

            if mode == "external" then
                ctx.use(depsCfg.external_channel)
                if (ctx.faults and ctx.faults.host_pkg_drifted) or (ctx.target_facts and ctx.target_facts.external_present == false) then
                    error("E_EXTERNAL_TOOL_MISSING: formal host probe found no matching external binary for " .. tostring(ctx.name))
                end
                local binDir = util.join(ctx.prefix, "bin")
                ctx.fs.mkdirs(binDir)
                local wrapName = tostring(extCfg.wrapper_bin or art.exe_name) .. exeExt
                local simHostBin = util.join(extCfg.virtual_host_bin_dir, wrapName)
                ctx.fs.write(util.join(binDir, wrapName), "#!/bin/sh\nexec '" .. simHostBin .. "' \"$@\"\n")
                local finalBinDir = util.join(ctx.final_prefix, "bin")
                local binMap = { [extCfg.wrapper_bin or art.exe_name] = util.join(finalBinDir, wrapName) }
                for _, aliasName in ipairs(art.exe_aliases or {}) do
                    local aliasExe = aliasName .. exeExt
                    ctx.fs.write(util.join(binDir, aliasExe), "#!/bin/sh\nexec '" .. simHostBin .. "' \"$@\"\n")
                    binMap[aliasName] = util.join(finalBinDir, aliasExe)
                end
                ctx.intent.record("external.bind", simHostBin, {
                    any_of_binaries = extCfg.any_of_binaries or {},
                    wrapper = "bin/" .. wrapName,
                    os = osName,
                }, "ok")
                return {
                    scope = "system",
                    portable = false,
                    actual_version = ver,
                    external_origin = simHostBin,
                    binaries = { finalBinDir },
                    bin_map = binMap,
                }
            end

            local chDef = macros.channels and macros.channels[mode]
            if chDef then
                ctx.use(chDef.plugin)
                local pkgName = (ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.package) or chDef.package
                if ctx.faults and ctx.faults.host_pkg_drifted then
                    error("E_SYSTEM_PACKAGE_DRIFT: virtual host package '" .. tostring(pkgName) .. "' drifted/missing on host")
                end
                if ctx.target_facts and ctx.target_facts.allow_host_install == false then
                    error("E_HOST_MUTATION_FORBIDDEN: installing '" .. tostring(pkgName) .. "' via " .. tostring(mode) .. " requires --allow-host-install")
                end
                local binDir = util.join(ctx.prefix, "bin")
                ctx.fs.mkdirs(binDir)
                local finalBinDir = util.join(ctx.final_prefix, "bin")
                local binMap = {}
                for _, bName in ipairs(chDef.binaries or {}) do
                    local bExe = bName .. exeExt
                    ctx.fs.write(util.join(binDir, bExe), "#!/bin/sh\nexec '" .. tostring(chDef.virtual_host_bin) .. "' \"$@\"\n")
                    binMap[bName] = util.join(finalBinDir, bExe)
                end
                ctx.intent.record("channel.install", tostring(mode) .. ":" .. tostring(pkgName), {
                    package = pkgName,
                    binaries = chDef.binaries or {},
                }, "ok")
                return {
                    scope = "system",
                    portable = false,
                    actual_version = ver,
                    external_origin = chDef.virtual_host_bin,
                    binaries = { finalBinDir },
                    bin_map = binMap,
                }
            end

            if mode == "source" then
                ctx.use(depsCfg.recipe)
                local cli = ctx.dep(depsCfg.cli)
                local markerPath = util.join(ctx.prefix, art.meta_marker_rel)
                ctx.fs.mkdirs(util.dirname(markerPath))
                ctx.fs.write(markerPath, tostring(ctx.name) .. "@" .. ver)
                ctx.intent.record("meta.forward", depsCfg.cli, {
                    has_cli = (cli ~= nil),
                    binaries = (cli and cli.binaries) or {},
                }, "ok")
                return {
                    scope = "store",
                    portable = true,
                    meta = true,
                    binaries = util.deepcopy((cli and cli.binaries) or {}),
                    bin_map = util.deepcopy((cli and cli.bin_map) or {}),
                }
            end

            error("E_MODE_UNSUPPORTED: " .. tostring(ctx.name) .. " does not support mode '" .. tostring(mode) .. "'")
        end,
    }
end

return M
