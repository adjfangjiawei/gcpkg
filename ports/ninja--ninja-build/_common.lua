-- ports/ninja--ninja-build/_common.lua
-- Pure behavior-only functional-point atomic build engine for Ninja 1.12.1.
-- Built directly via plugins/systems/cc[bootstrap] (ZERO CMake/gmake/ninja bootstrap cycle!).
-- ZERO static values in Lua: all URLs, SHA-256, sources, defines, and metadata live in
-- platform_macros.yaml and atoms.yaml.
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local M = {}

local function family_dir_for(ctx)
    local pdir = ctx.port_dir or "."
    if ctx.fs and ctx.fs.isfile(util.join(pdir, "platform_macros.yaml")) then return pdir end
    if ctx.family_dir and ctx.fs and ctx.fs.isfile(util.join(ctx.family_dir, "platform_macros.yaml")) then return ctx.family_dir end
    return util.dirname(pdir)
end

local function read_family_yaml(ctx, relPath)
    local full = util.join(family_dir_for(ctx), relPath)
    local txt = ctx.fs and ctx.fs.read(full) or nil
    if not txt then error("E_PORT_MISSING_DATA_YAML: failed to read " .. tostring(full)) end
    return yaml.parse(txt) or {}
end

local function load_macros(ctx) return read_family_yaml(ctx, "platform_macros.yaml") end

local function load_atoms(ctx, macros)
    return read_family_yaml(ctx, assert(macros.files and macros.files.atoms, "platform_macros.yaml missing files.atoms"))
end

local function lookup_by_os(tbl, osName)
    if type(tbl) ~= "table" then return "" end
    if tbl[osName] ~= nil then return tbl[osName] end
    return tbl.default or ""
end

local function target_os_name(ctx, macros)
    local defs = macros.abi_defaults or {}
    return (ctx.target_facts and ctx.target_facts.os) or defs.default_os
end

local function resolve_defines(ctx, macros)
    local d = macros.defines or {}
    local out = util.deepcopy(d.base or {})
    local osName = target_os_name(ctx, macros)
    if type(d[osName]) == "table" then
        for _, v in ipairs(d[osName]) do out[#out + 1] = v end
    end
    local af = ctx.active_features or {}
    if af.pselect and type(d.pselect) == "table" then
        for _, v in ipairs(d.pselect) do out[#out + 1] = v end
    end
    return out
end

local function atom_sources_for_os(spec, osName)
    if type(spec.sources) == "table" and #spec.sources > 0 then
        return spec.sources
    end
    if osName == "windows" and type(spec.sources_windows) == "table" then
        return spec.sources_windows
    end
    return spec.sources_posix or {}
end

-- Dependency ids that apply to `osName`; an entry is an id or `{ id, os }`.
local function dep_ids(spec, osName)
    local out = {}
    for _, d in ipairs(spec.deps or {}) do
        if type(d) ~= "table" then
            out[#out + 1] = d
        elseif d.os == osName then
            out[#out + 1] = d.id
        end
    end
    return out
end

local function source_path(e) return type(e) == "table" and e.src or e end

local function formal_abi(ctx, macros)
    local defs = macros.abi_defaults or {}
    local tgt = ctx.target_facts or {}
    local osName = tgt.os or defs.default_os
    local libc = tgt.libc or lookup_by_os(defs.libc_by_os, osName)
    local stdlib = tgt.stdlib or lookup_by_os(defs.stdlib_by_os, osName)
    local abi = { os = osName, arch = tgt.arch or defs.default_arch, libc = libc, stdlib = stdlib }
    if libc == lookup_by_os(defs.libc_by_os, defs.default_os) and defs.min_glibc then
        abi.min_glibc = defs.min_glibc
    end
    return abi
end

local function atom_name_from_ctx(ctx)
    local leaf = tostring(ctx.port_id or ctx.name or ""):match("([^/]+)$")
    if not leaf or leaf == "" then error("E_PORT_INVALID: cannot derive atom name from " .. tostring(ctx.port_id)) end
    return leaf
end

function M.headers()
    return {
        resolve_inputs = function(ctx)
            local macros = load_macros(ctx)
            local src = macros.source or {}
            return { version = ctx.version or macros.version, url = src.url, sha256 = src.sha256, locked = true, digests = { src.sha256 } }
        end,
        build = function(ctx)
            local macros = load_macros(ctx)
            local depsCfg = macros.deps or {}
            local src = macros.source or {}
            local art = macros.artifacts or {}
            local osName = target_os_name(ctx, macros)
            local hdrPaths = util.deepcopy(src.header_extract_paths or {})
            if osName == "windows" then
                for _, wh in ipairs(src.windows_header_extract_paths or {}) do hdrPaths[#hdrPaths + 1] = wh end
            end
            local ht = ctx.use(depsCfg.http_tar)
            local srcDir = ht.prepare({
                url = src.url,
                sha256 = src.sha256,
                strip = src.strip,
                extract_paths = hdrPaths,
            }, ctx.src_dir, {
                scope = ctx,
                fs = ctx.fs,
                offline = ctx.offline,
                cache_dir = ctx.cache_dir,
                log = ctx.log,
            })
            local dstDir = util.join(ctx.prefix, "include", art.header_subdir)
            ctx.fs.mkdirs(dstDir)
            for _, rel in ipairs(hdrPaths) do
                local sp = util.join(srcDir, rel)
                if ctx.fs.isfile(sp) then
                    ctx.fs.copy(sp, util.join(dstDir, util.basename(rel)))
                end
            end
            return {
                scope = "store",
                portable = true,
                includes = { util.join(ctx.final_prefix or ctx.prefix, "include", art.header_subdir) },
            }
        end,
        formal_install = function(ctx)
            local macros = load_macros(ctx)
            local depsCfg = macros.deps or {}
            local src = macros.source or {}
            local art = macros.artifacts or {}
            ctx.use(depsCfg.http_tar)
            ctx.sim:fetch_source(src.url, src.sha256, { cached = (not (ctx.faults and ctx.faults.network_down)) })
            local dstDir = util.join(ctx.prefix, "include", art.header_subdir)
            ctx.fs.mkdirs(dstDir)
            for _, rel in ipairs(src.header_extract_paths or {}) do
                ctx.fs.write(util.join(dstDir, util.basename(rel)), "/* formal header: " .. tostring(rel) .. " */\n")
            end
            ctx.intent.record("source.extract", util.join("include", art.header_subdir), {
                version = ctx.version or macros.version,
                sha256 = src.sha256,
                headers = #(src.header_extract_paths or {}),
            }, "ok")
            return {
                scope = "store",
                portable = true,
                includes = { util.join(ctx.final_prefix, "include", art.header_subdir) },
            }
        end,
    }
end

function M.atom()
    local function resolve_atom(ctx)
        local macros = load_macros(ctx)
        local atomsDoc = load_atoms(ctx, macros)
        local name = atom_name_from_ctx(ctx)
        local spec = atomsDoc.atoms and atomsDoc.atoms[name]
        if type(spec) ~= "table" then error("E_PORT_MISSING_DATA_YAML: atom '" .. name .. "' missing in atoms.yaml") end
        return macros, name, spec
    end

    return {
        resolve_inputs = function(ctx)
            local macros, name, spec = resolve_atom(ctx)
            local src = macros.source or {}
            local osName = target_os_name(ctx, macros)
            return {
                version = ctx.version or macros.version,
                url = src.url,
                sha256 = src.sha256,
                atom = name,
                sources = atom_sources_for_os(spec, osName),
                locked = true,
                digests = util.concat({ src.sha256 }, spec.defines and ctx.use(macros.deps.recipe).atomic.patch_digests(ctx, spec.sources) or {}),
            }
        end,
        build = function(ctx)
            local macros, name, spec = resolve_atom(ctx)
            local depsCfg = macros.deps or {}
            local src = macros.source or {}
            local art = macros.artifacts or {}
            local cc = ctx.use(depsCfg.cc_bootstrap)
            local ht = ctx.use(depsCfg.http_tar)
            local hdr = assert(ctx.dep(depsCfg.headers), "E_UNDECLARED_PLUGIN_DEPENDENCY: missing " .. tostring(depsCfg.headers))
            local osName = target_os_name(ctx, macros)
            local relSrcs = atom_sources_for_os(spec, osName)
            local extract = {}
            for _, e in ipairs(relSrcs) do extract[#extract + 1] = source_path(e) end
            local srcDir = ht.prepare({
                url = src.url,
                sha256 = src.sha256,
                strip = src.strip,
                extract_paths = extract,
            }, ctx.src_dir, {
                scope = ctx,
                fs = ctx.fs,
                offline = ctx.offline,
                cache_dir = ctx.cache_dir,
                log = ctx.log,
            })
            local fullSrcs = {}
            for _, e in ipairs(relSrcs) do
                local p = util.join(srcDir, source_path(e))
                if type(e) == "table" and e.patch then
                    -- §7.0.4: cut the shared file down to the functions this atom owns.
                    local atomic = ctx.use(depsCfg.recipe).atomic
                    local doc = atomic.read_family_yaml(ctx, e.patch)
                    p = atomic.patch_file_anchors(p, util.join(ctx.build_dir, "patched_src", e.src), doc.rules, { port = ctx.port_id, fs = ctx.fs })
                end
                fullSrcs[#fullSrcs + 1] = p
            end
            local libName = tostring(art.lib_prefix) .. name:gsub("%-", "_")
            local libFile = lookup_by_os(art.static_lib_prefix_by_os, osName) .. libName .. lookup_by_os(art.static_lib_ext_by_os, osName)
            local outLib = util.join(ctx.prefix, "lib", libFile)
            cc.static_lib({
                cxx = true,
                sources = fullSrcs,
                includes = util.concat(hdr.includes or {}, { util.join(srcDir, "src") }),
                defines = util.concat(resolve_defines(ctx, macros), spec.defines or {}),
                std = macros.cxx_std,
                pic = true,
                output = outLib,
                cwd = srcDir,
                build_dir = ctx.build_dir,
                exec = ctx.exec,
                env = ctx.env,
                log = ctx.log,
            })
            return {
                scope = "store",
                portable = true,
                linkage = "static",
                includes = util.deepcopy(hdr.includes or {}),
                libdirs = { util.join(ctx.final_prefix or ctx.prefix, "lib") },
                libs = { libName },
            }
        end,
        formal_install = function(ctx)
            local macros, name, spec = resolve_atom(ctx)
            local depsCfg = macros.deps or {}
            local src = macros.source or {}
            local art = macros.artifacts or {}
            ctx.use(depsCfg.cc_bootstrap)
            ctx.use(depsCfg.http_tar)
            if not ctx.dep(depsCfg.headers) then
                error("E_UNDECLARED_PLUGIN_DEPENDENCY: atom '" .. name .. "' requires " .. tostring(depsCfg.headers))
            end
            for _, e in ipairs(spec.sources or {}) do
                if type(e) == "table" and e.patch then ctx.use(depsCfg.recipe).atomic.read_family_yaml(ctx, e.patch) end
            end
            for _, depId in ipairs(dep_ids(spec, target_os_name(ctx, macros))) do
                if not ctx.dep(depId) then
                    error("E_UNDECLARED_PLUGIN_DEPENDENCY: atom '" .. name .. "' requires " .. tostring(depId))
                end
            end
            ctx.sim:fetch_source(src.url, src.sha256, { cached = (not (ctx.faults and ctx.faults.network_down)) })
            local osName = target_os_name(ctx, macros)
            local relSrcs = atom_sources_for_os(spec, osName)
            local libName = tostring(art.lib_prefix) .. name:gsub("%-", "_")
            local libFile = lookup_by_os(art.static_lib_prefix_by_os, osName) .. libName .. lookup_by_os(art.static_lib_ext_by_os, osName)
            ctx.fs.mkdirs(util.join(ctx.prefix, "lib"))
            ctx.fs.write(util.join(ctx.prefix, "lib", libFile), tostring(art.formal_archive_header) .. "-- formal atom: " .. name .. "\n")
            ctx.intent.record("atomic.compile", "lib/" .. libFile, {
                atom = name,
                builder = depsCfg.cc_bootstrap,
                source_count = #relSrcs,
            }, "ok")
            return {
                scope = "store",
                portable = true,
                linkage = "static",
                libdirs = { util.join(ctx.final_prefix, "lib") },
                libs = { libName },
                abi_requirements = formal_abi(ctx, macros),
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
            return {
                version = ctx.version or macros.version,
                url = src.url,
                sha256 = src.sha256,
                sources = atomsDoc.cli.sources,
                locked = true,
                digests = { src.sha256 },
            }
        end,
        build = function(ctx)
            local macros = load_macros(ctx)
            local atomsDoc = load_atoms(ctx, macros)
            local depsCfg = macros.deps or {}
            local src = macros.source or {}
            local art = macros.artifacts or {}
            local cc = ctx.use(depsCfg.cc_bootstrap)
            local ht = ctx.use(depsCfg.http_tar)
            local hdr = assert(ctx.dep(depsCfg.headers), "missing headers dep")
            local srcDir = ht.prepare({
                url = src.url,
                sha256 = src.sha256,
                strip = src.strip,
                extract_paths = atomsDoc.cli.sources,
            }, ctx.src_dir, {
                scope = ctx,
                fs = ctx.fs,
                offline = ctx.offline,
                cache_dir = ctx.cache_dir,
                log = ctx.log,
            })
            local fullSrcs = {}
            for _, rel in ipairs(atomsDoc.cli.sources or {}) do fullSrcs[#fullSrcs + 1] = util.join(srcDir, rel) end
            local libDirs, libs = {}, {}
            for _, depId in ipairs(dep_ids(atomsDoc.cli, target_os_name(ctx, macros))) do
                local d = assert(ctx.dep(depId), "missing cli dep " .. depId)
                for _, ld in ipairs(d.libdirs or {}) do libDirs[#libDirs + 1] = ld end
                for _, l in ipairs(d.libs or {}) do libs[#libs + 1] = l end
            end
            local osName = target_os_name(ctx, macros)
            local exeExt = lookup_by_os(art.exe_ext_by_os, osName)
            local mainExe = art.exe_name .. exeExt
            local outExe = util.join(ctx.prefix, "bin", mainExe)
            cc.executable({
                cxx = true,
                sources = fullSrcs,
                includes = util.concat(hdr.includes or {}, { util.join(srcDir, "src") }),
                defines = resolve_defines(ctx, macros),
                libdirs = util.uniq(libDirs),
                libs = libs,
                std = macros.cxx_std,
                output = outExe,
                cwd = srcDir,
                build_dir = ctx.build_dir,
                exec = ctx.exec,
                env = ctx.env,
                log = ctx.log,
            })
            local finalBin = util.join(ctx.final_prefix or ctx.prefix, "bin")
            return {
                scope = "store",
                portable = true,
                binaries = { finalBin },
                bin_map = { [art.exe_name] = util.join(finalBin, mainExe) },
                exports_link_artifacts = false,
            }
        end,
        formal_install = function(ctx)
            local macros = load_macros(ctx)
            local atomsDoc = load_atoms(ctx, macros)
            local depsCfg = macros.deps or {}
            local src = macros.source or {}
            local art = macros.artifacts or {}
            ctx.use(depsCfg.cc_bootstrap)
            ctx.use(depsCfg.http_tar)
            if not ctx.dep(depsCfg.headers) then error("E_UNDECLARED_PLUGIN_DEPENDENCY: cli requires headers") end
            for _, depId in ipairs(dep_ids(atomsDoc.cli, target_os_name(ctx, macros))) do
                if not ctx.dep(depId) then error("E_UNDECLARED_PLUGIN_DEPENDENCY: cli requires " .. depId) end
            end
            ctx.sim:fetch_source(src.url, src.sha256, { cached = (not (ctx.faults and ctx.faults.network_down)) })
            local osName = target_os_name(ctx, macros)
            local exeExt = lookup_by_os(art.exe_ext_by_os, osName)
            local mainExe = art.exe_name .. exeExt
            local binDir = util.join(ctx.prefix, "bin")
            local finalBin = util.join(ctx.final_prefix, "bin")
            ctx.fs.mkdirs(binDir)
            ctx.fs.write(util.join(binDir, mainExe), tostring(art.formal_exe_marker))
            ctx.intent.record("atomic.link_exe", "bin/" .. mainExe, {
                version = ctx.version or macros.version,
                linked_deps = #dep_ids(atomsDoc.cli, osName),
            }, "ok")
            return {
                scope = "store",
                portable = true,
                binaries = { finalBin },
                bin_map = { [art.exe_name] = util.join(finalBin, mainExe) },
                exports_link_artifacts = false,
                abi_requirements = formal_abi(ctx, macros),
            }
        end,
    }
end

function M.meta()
    return {
        resolve_inputs = function(ctx)
            local macros = load_macros(ctx)
            return { mode = ctx.mode or (ctx.doc and ctx.doc.default_mode), version = ctx.version or macros.version }
        end,
        build = function(ctx)
            local macros = load_macros(ctx)
            local depsCfg = macros.deps or {}
            local mode = ctx.mode or (ctx.doc and ctx.doc.default_mode)
            if mode == "external" then
                local ext = ctx.use(depsCfg.external_channel)
                return ext.bind_external(ctx, (ctx.mode_def and ctx.mode_def.probe) or {})
            end
            local chDef = macros.channels and macros.channels[mode]
            if chDef then
                local ch = ctx.use(chDef.plugin)
                return ch.install(ctx, (ctx.mode_def and ctx.mode_def.channel) or { package = chDef.package }, {
                    version_range = ctx.doc and ctx.doc.version_range,
                })
            end
            if mode == "source" then
                local cli = ctx.dep(depsCfg.cli)
                return {
                    scope = "store",
                    portable = true,
                    meta = true,
                    binaries = util.deepcopy((cli and cli.binaries) or {}),
                    bin_map = util.deepcopy((cli and cli.bin_map) or {}),
                    exports_link_artifacts = false,
                }
            end
            error("E_MODE_UNSUPPORTED: ports/ninja--ninja-build does not support mode '" .. tostring(mode) .. "'")
        end,
        formal_install = function(ctx)
            local macros = load_macros(ctx)
            local depsCfg = macros.deps or {}
            local art = macros.artifacts or {}
            local extCfg = macros.external or {}
            local mode = ctx.mode or (ctx.doc and ctx.doc.default_mode)
            local osName = target_os_name(ctx, macros)
            local exeExt = lookup_by_os(art.exe_ext_by_os, osName)
            local ver = tostring(ctx.version or macros.version)
            local mainExe = art.exe_name .. exeExt

            if mode == "external" then
                ctx.use(depsCfg.external_channel)
                if (ctx.faults and ctx.faults.host_pkg_drifted) or (ctx.target_facts and ctx.target_facts.external_present == false) then
                    error("E_EXTERNAL_TOOL_MISSING: formal host probe found no external ninja binary")
                end
                local binDir = util.join(ctx.prefix, "bin")
                local finalBin = util.join(ctx.final_prefix, "bin")
                ctx.fs.mkdirs(binDir)
                local simHostBin = util.join(extCfg.virtual_host_bin_dir, mainExe)
                ctx.fs.write(util.join(binDir, mainExe), "#!/bin/sh\nexec '" .. simHostBin .. "' \"$@\"\n")
                ctx.intent.record("external.bind", simHostBin, { binaries = extCfg.probe_binaries, os = osName }, "ok")
                return {
                    scope = "system",
                    portable = false,
                    actual_version = ver,
                    external_origin = simHostBin,
                    binaries = { finalBin },
                    bin_map = { [art.exe_name] = util.join(finalBin, mainExe) },
                    exports_link_artifacts = false,
                }
            end

            local chDef = macros.channels and macros.channels[mode]
            if chDef then
                ctx.use(chDef.plugin)
                local pkgName = (ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.package) or chDef.package
                if ctx.faults and ctx.faults.host_pkg_drifted then
                    error("E_SYSTEM_PACKAGE_DRIFT: virtual host package '" .. tostring(pkgName) .. "' drifted")
                end
                if ctx.target_facts and ctx.target_facts.allow_host_install == false then
                    error("E_HOST_MUTATION_FORBIDDEN: installing '" .. tostring(pkgName) .. "' requires --allow-host-install")
                end
                local binDir = util.join(ctx.prefix, "bin")
                local finalBin = util.join(ctx.final_prefix, "bin")
                ctx.fs.mkdirs(binDir)
                local simHostBin = util.join(chDef.virtual_host_bin_dir, mainExe)
                ctx.fs.write(util.join(binDir, mainExe), "#!/bin/sh\nexec '" .. simHostBin .. "' \"$@\"\n")
                ctx.intent.record("channel.install", tostring(mode) .. ":" .. tostring(pkgName), { package = pkgName }, "ok")
                return {
                    scope = "system",
                    portable = false,
                    actual_version = ver,
                    external_origin = simHostBin,
                    binaries = { finalBin },
                    bin_map = { [art.exe_name] = util.join(finalBin, mainExe) },
                    exports_link_artifacts = false,
                }
            end

            if mode == "source" then
                local cli = ctx.dep(depsCfg.cli)
                local markerPath = util.join(ctx.prefix, art.meta_marker_rel)
                ctx.fs.mkdirs(util.dirname(markerPath))
                ctx.fs.write(markerPath, tostring(ctx.port_id) .. "@" .. ver)
                ctx.intent.record("meta.forward", depsCfg.cli, { has_cli = (cli ~= nil) }, "ok")
                return {
                    scope = "store",
                    portable = true,
                    meta = true,
                    binaries = util.deepcopy((cli and cli.binaries) or {}),
                    bin_map = util.deepcopy((cli and cli.bin_map) or {}),
                    exports_link_artifacts = false,
                }
            end

            error("E_MODE_UNSUPPORTED: ports/ninja--ninja-build does not support mode '" .. tostring(mode) .. "'")
        end,
    }
end

return M
