-- ports/winsdk--microsoft/_common.lua
-- Pure behavior-only modular installer for Microsoft Windows SDK 10.0.28000.3231.
-- Supports 4 installation modes:
--   1. `binary`   : Portable zero-host-mutation Store install from official Microsoft NuGet .nupkg archives
--                   (Microsoft.Windows.SDK.CPP + Microsoft.Windows.SDK.CPP.<arch>, SHA-256 verified)
--   2. `winget`   : Windows Package Manager host channel
--   3. `choco`    : Chocolatey host channel
--   4. `external` : Stage-0 host Windows SDK probe binding
-- ZERO static values in Lua: all URLs, SHA-256s, NuGet paths & component definitions live in facts.yaml.
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")
local version = require("gcpkg.version")

local M = {}

local function family_dir_for(ctx)
    local pdir = ctx.port_dir or "."
    if ctx.fs and ctx.fs.isfile(util.join(pdir, "facts.yaml")) then return pdir end
    if ctx.family_dir and ctx.fs and ctx.fs.isfile(util.join(ctx.family_dir, "facts.yaml")) then
        return ctx.family_dir
    end
    return util.dirname(pdir)
end

local function load_facts(ctx)
    local p = util.join(family_dir_for(ctx), "facts.yaml")
    local txt = ctx.fs and ctx.fs.read(p) or nil
    if not txt then error("E_PORT_MISSING_DATA_YAML: failed to read " .. tostring(p)) end
    return yaml.parse(txt) or {}
end

local function check_version_range(ctx, facts)
    local ver = tostring(ctx.version or facts.version or "")
    local rng = facts.version_range or (ctx.doc and ctx.doc.version_range)
    if ver ~= "" and rng and not version.satisfies(ver, rng) then
        error("E_VERSION_OUT_OF_RANGE: " .. tostring(ctx.port_id) .. " version " .. ver .. " outside " .. tostring(rng))
    end
    return ver
end

local function sdk_arch(ctx, facts)
    local raw = (ctx.target_facts and ctx.target_facts.arch) or "x86_64"
    local am = facts.arch_map or {}
    return am[raw] or am.default or "x64"
end

local function exe_ext(ctx, facts)
    local osName = (ctx.target_facts and ctx.target_facts.os) or "windows"
    local m = (facts.artifacts and facts.artifacts.exe_ext_by_os) or {}
    return m[osName] or m.default or ".exe"
end

local function comp_name(ctx)
    return assert(tostring(ctx.port_id or ctx.name or ""):match("([^/]+)$"), "E_PORT_INVALID: cannot derive component name")
end

local function acquire_nupkg(ctx, facts, pkgSpec, extractPaths)
    local acq = ctx.use(facts.deps.source_acquire)
    return acq.prepare({
        url = pkgSpec.url,
        sha256 = pkgSpec.sha256,
        strip = 0,
        extract_paths = extractPaths,
    }, ctx.src_dir, {
        scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
        cache_dir = ctx.cache_dir,
        port_dir = ctx.port_dir,
        log = ctx.log,
    })
end

function M.component()
    return {
        resolve_inputs = function(ctx)
            local facts = load_facts(ctx)
            local cname = comp_name(ctx)
            local cspec = assert(facts.components and facts.components[cname], "missing component " .. cname)
            local arch = sdk_arch(ctx, facts)
            local basePkg = assert(facts.nuget_packages and facts.nuget_packages.base, "missing base nuget package")
            local archPkg = (cspec.kind == "sdk_lib") and facts.nuget_packages[arch] or nil
            return {
                version = check_version_range(ctx, facts),
                component = cname,
                arch = arch,
                base_url = basePkg.url,
                base_sha256 = basePkg.sha256,
                arch_url = archPkg and archPkg.url or nil,
                arch_sha256 = archPkg and archPkg.sha256 or nil,
            }
        end,

        build = function(ctx)
            local facts = load_facts(ctx)
            check_version_range(ctx, facts)
            local cname = comp_name(ctx)
            local cspec = assert(facts.components and facts.components[cname], "missing component " .. cname)
            local arch = sdk_arch(ctx, facts)
            local sdkVer = tostring(facts.sdk_version)
            local basePkg = assert(facts.nuget_packages and facts.nuget_packages.base, "missing base nuget package")
            local ext = exe_ext(ctx, facts)

            if cspec.kind == "bin" then
                local srcSub = util.join("c", "bin", sdkVer, arch)
                local paths = {}
                for _, b in ipairs(cspec.bins or {}) do paths[#paths + 1] = util.join(srcSub, b .. ext) end
                for _, ef in ipairs(cspec.extra_files or {}) do paths[#paths + 1] = util.join(srcSub, ef) end
                local srcDir = acquire_nupkg(ctx, facts, basePkg, paths)
                local binDir = util.join(ctx.prefix, "bin")
                local finalBin = util.join(ctx.final_prefix or ctx.prefix, "bin")
                ctx.fs.mkdirs(binDir)
                local binMap = {}
                for _, b in ipairs(cspec.bins or {}) do
                    local fn = b .. ext
                    local sp = util.join(srcDir, srcSub, fn)
                    if ctx.fs.isfile(sp) then ctx.fs.copy(sp, util.join(binDir, fn)) end
                    binMap[b] = util.join(finalBin, fn)
                end
                for _, ef in ipairs(cspec.extra_files or {}) do
                    local sp = util.join(srcDir, srcSub, ef)
                    if ctx.fs.isfile(sp) then ctx.fs.copy(sp, util.join(binDir, ef)) end
                end
                return {
                    scope = "store",
                    portable = true,
                    binaries = { finalBin },
                    bin_map = binMap,
                    exports_link_artifacts = false,
                }
            end

            local out = {
                scope = "store",
                portable = true,
                includes = {},
                libdirs = {},
            }
            if cspec.nuget_inc_src and cspec.install_inc then
                local dstInc = util.join(ctx.prefix, cspec.install_inc)
                ctx.fs.mkdirs(dstInc)
                if cspec.full_inc_tree == true then
                    local baseDir = acquire_nupkg(ctx, facts, basePkg, { cspec.nuget_inc_src })
                    local srcInc = util.join(baseDir, cspec.nuget_inc_src)
                    if ctx.fs.isdir(srcInc) then ctx.fs.copy_tree(srcInc, dstInc) end
                else
                    local hPaths = {}
                    for _, h in ipairs(cspec.sample_headers or {}) do
                        hPaths[#hPaths + 1] = util.join(cspec.nuget_inc_src, h)
                    end
                    local baseDir = acquire_nupkg(ctx, facts, basePkg, hPaths)
                    local srcInc = util.join(baseDir, cspec.nuget_inc_src)
                    for _, h in ipairs(cspec.sample_headers or {}) do
                        local sp = util.join(srcInc, h)
                        if ctx.fs.isfile(sp) then
                            local dp = util.join(dstInc, h)
                            ctx.fs.mkdirs(util.dirname(dp))
                            ctx.fs.copy(sp, dp)
                        end
                    end
                end
                out.includes = { util.join(ctx.final_prefix or ctx.prefix, cspec.install_inc) }
            end
            if cspec.kind == "sdk_lib" then
                local archPkg = assert(facts.nuget_packages[arch], "E_BINARY_UNSUPPORTED_PLATFORM: no WinSDK NuGet package for arch " .. arch)
                local libSrcRel = util.join("c", cspec.nuget_lib_subdir, arch)
                local libPaths = {}
                local wantLibs = {}
                for _, lf in ipairs(cspec.sample_libs or {}) do
                    libPaths[#libPaths + 1] = util.join(libSrcRel, lf)
                    wantLibs[tostring(lf):lower()] = tostring(lf)
                end
                local archDir = acquire_nupkg(ctx, facts, archPkg, (#libPaths > 0) and libPaths or { libSrcRel })
                local installLibRel = util.join(cspec.install_lib_prefix, arch)
                local dstLib = util.join(ctx.prefix, installLibRel)
                local srcLib = util.join(archDir, libSrcRel)
                ctx.fs.mkdirs(dstLib)
                if ctx.fs.isdir(srcLib) then
                    for _, rel in ipairs(ctx.fs.walk_files(srcLib) or {}) do
                        local bn = util.basename(rel):lower()
                        if wantLibs[bn] then
                            ctx.fs.copy(util.join(srcLib, rel), util.join(dstLib, wantLibs[bn]))
                        end
                    end
                end
                out.libdirs = { util.join(ctx.final_prefix or ctx.prefix, installLibRel) }
            end
            return out
        end,

        formal_install = function(ctx)
            local facts = load_facts(ctx)
            local ver = check_version_range(ctx, facts)
            local cname = comp_name(ctx)
            local cspec = assert(facts.components and facts.components[cname], "missing component " .. cname)
            local arch = sdk_arch(ctx, facts)
            local basePkg = assert(facts.nuget_packages and facts.nuget_packages.base, "missing base nuget package")
            ctx.use(facts.deps.source_acquire)
            ctx.use(facts.deps.archive_7z)
            local cached = not (ctx.faults and ctx.faults.network_down)
            ctx.sim:fetch_source(basePkg.url, basePkg.sha256, { cached = cached })

            if cspec.kind == "bin" then
                local ext = exe_ext(ctx, facts)
                local binDir = util.join(ctx.prefix, "bin")
                local finalBin = util.join(ctx.final_prefix, "bin")
                ctx.fs.mkdirs(binDir)
                local binMap = {}
                for _, b in ipairs(cspec.bins or {}) do
                    local fn = b .. ext
                    ctx.fs.write(util.join(binDir, fn), tostring(facts.artifacts.formal_exe_marker))
                    binMap[b] = util.join(finalBin, fn)
                end
                ctx.intent.record("nuget.extract_tools", cname, {
                    package = basePkg.id, version = ver, arch = arch, bins = cspec.bins,
                }, "ok")
                return {
                    scope = "store",
                    portable = true,
                    binaries = { finalBin },
                    bin_map = binMap,
                    exports_link_artifacts = false,
                }
            end

            local out = {
                scope = "store",
                portable = true,
                includes = {},
                libdirs = {},
            }
            if cspec.install_inc then
                local dstInc = util.join(ctx.prefix, cspec.install_inc)
                ctx.fs.mkdirs(dstInc)
                for _, h in ipairs(cspec.sample_headers or {}) do
                    local hp = util.join(dstInc, h)
                    ctx.fs.mkdirs(util.dirname(hp))
                    ctx.fs.write(hp, "/* formal Windows SDK " .. tostring(ver) .. " header: " .. h .. " */\n")
                end
                out.includes = { util.join(ctx.final_prefix, cspec.install_inc) }
            end
            if cspec.kind == "sdk_lib" then
                local archPkg = assert(facts.nuget_packages[arch], "E_BINARY_UNSUPPORTED_PLATFORM: no WinSDK NuGet package for arch " .. arch)
                ctx.sim:fetch_source(archPkg.url, archPkg.sha256, { cached = cached })
                local installLibRel = util.join(cspec.install_lib_prefix, arch)
                local dstLib = util.join(ctx.prefix, installLibRel)
                ctx.fs.mkdirs(dstLib)
                for _, lf in ipairs(cspec.sample_libs or {}) do
                    ctx.fs.write(util.join(dstLib, lf), tostring(facts.artifacts.formal_lib_marker) .. ": " .. lf .. "\n")
                end
                out.libdirs = { util.join(ctx.final_prefix, installLibRel) }
            end
            ctx.intent.record("nuget.extract_sdk", cname, {
                package = basePkg.id, version = ver, arch = arch, include = cspec.install_inc,
            }, "ok")
            return out
        end,
    }
end

local function aggregate_subports(ctx, facts)
    local umb = (facts.artifacts and facts.artifacts.umbrella_subports) or {}
    local bins, binMap, incs, libdirs = {}, {}, {}, {}
    local function merge_dep(depId, required)
        local d = ctx.dep(depId)
        if not d then
            if required then
                error("E_UNDECLARED_PLUGIN_DEPENDENCY: WinSDK binary umbrella requires " .. tostring(depId))
            end
            return
        end
        for _, b in ipairs(d.binaries or {}) do bins[#bins + 1] = b end
        for k, v in pairs(d.bin_map or {}) do binMap[k] = v end
        for _, i in ipairs(d.includes or {}) do incs[#incs + 1] = i end
        for _, l in ipairs(d.libdirs or {}) do libdirs[#libdirs + 1] = l end
    end
    for _, depId in ipairs(umb.core or {}) do merge_dep(depId, true) end
    for _, depId in ipairs(umb.optional or {}) do merge_dep(depId, false) end
    return util.uniq(bins), binMap, util.uniq(incs), util.uniq(libdirs)
end

local function populate_host_sdk_virtual(ctx, facts, hostOrigin)
    local ext = exe_ext(ctx, facts)
    local binDir = util.join(ctx.prefix, "bin")
    local finalBin = util.join(ctx.final_prefix, "bin")
    ctx.fs.mkdirs(binDir)
    local binMap = {}
    for _, b in ipairs(facts.artifacts.external_binaries or {}) do
        local fn = b .. ext
        ctx.fs.write(util.join(binDir, fn), tostring(facts.artifacts.formal_exe_marker))
        binMap[b] = util.join(finalBin, fn)
    end
    local incs, libdirs = {}, {}
    for _, rel in ipairs(facts.artifacts.external_include_subdirs or {}) do
        ctx.fs.mkdirs(util.join(ctx.prefix, rel))
        incs[#incs + 1] = util.join(ctx.final_prefix, rel)
    end
    for _, rel in ipairs(facts.artifacts.external_lib_subdirs or {}) do
        ctx.fs.mkdirs(util.join(ctx.prefix, rel))
        libdirs[#libdirs + 1] = util.join(ctx.final_prefix, rel)
    end
    return { finalBin }, binMap, incs, libdirs
end

function M.meta()
    return {
        resolve_inputs = function(ctx)
            local facts = load_facts(ctx)
            return {
                port = ctx.port_id,
                mode = ctx.mode or (ctx.doc and ctx.doc.default_mode),
                version = check_version_range(ctx, facts),
                arch = sdk_arch(ctx, facts),
            }
        end,

        build = function(ctx)
            local facts = load_facts(ctx)
            check_version_range(ctx, facts)
            local mode = ctx.mode or (ctx.doc and ctx.doc.default_mode)
            if mode == "external" then
                return ctx.use(facts.deps.external_channel).bind_external(ctx, (ctx.mode_def and ctx.mode_def.probe) or {})
            end
            local chDef = facts.channels and facts.channels[mode]
            if chDef then
                return ctx.use(chDef.plugin).install(ctx, (ctx.mode_def and ctx.mode_def.channel) or { package = chDef.package })
            end
            if mode == "binary" then
                if facts.deps.meta_recipe and ctx.has and ctx.has(facts.deps.meta_recipe) then
                    ctx.use(facts.deps.meta_recipe)
                end
                local bins, binMap, incs, libdirs = aggregate_subports(ctx, facts)
                return {
                    scope = "store",
                    portable = true,
                    meta = true,
                    binaries = bins,
                    bin_map = binMap,
                    includes = incs,
                    libdirs = libdirs,
                }
            end
            error("E_MODE_UNSUPPORTED: " .. tostring(ctx.port_id) .. " does not support mode '" .. tostring(mode) .. "'")
        end,

        formal_install = function(ctx)
            local facts = load_facts(ctx)
            local ver = check_version_range(ctx, facts)
            local mode = ctx.mode or (ctx.doc and ctx.doc.default_mode)

            if mode == "external" then
                ctx.use(facts.deps.external_channel)
                if (ctx.faults and ctx.faults.host_pkg_drifted) or (ctx.target_facts and ctx.target_facts.external_present == false) then
                    error("E_EXTERNAL_TOOL_MISSING: formal host probe found no external Windows SDK")
                end
                local hostOrigin = facts.external.virtual_host_bin_dir
                local bins, binMap, incs, libdirs = populate_host_sdk_virtual(ctx, facts, hostOrigin)
                ctx.intent.record("external.bind", hostOrigin, {
                    port = ctx.port_id, version = ver, binaries = facts.artifacts.external_binaries,
                }, "ok")
                return {
                    scope = "system",
                    portable = false,
                    actual_version = ver,
                    external_origin = hostOrigin,
                    binaries = bins,
                    bin_map = binMap,
                    includes = incs,
                    libdirs = libdirs,
                }
            end

            local chDef = facts.channels and facts.channels[mode]
            if chDef then
                ctx.use(chDef.plugin)
                local pkgName = (ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.package) or chDef.package
                if ctx.faults and ctx.faults.host_pkg_drifted then
                    error("E_SYSTEM_PACKAGE_DRIFT: virtual host Windows SDK package '" .. tostring(pkgName) .. "' drifted")
                end
                if ctx.target_facts and ctx.target_facts.allow_host_install == false then
                    error("E_HOST_MUTATION_FORBIDDEN: installing '" .. tostring(pkgName) .. "' via " .. tostring(mode) .. " requires --allow-host-install")
                end
                local bins, binMap, incs, libdirs = populate_host_sdk_virtual(ctx, facts, chDef.virtual_host_bin_dir)
                ctx.intent.record("channel.install", tostring(mode) .. ":" .. tostring(pkgName), {
                    port = ctx.port_id, package = pkgName, version = ver,
                }, "ok")
                return {
                    scope = "system",
                    portable = false,
                    actual_version = ver,
                    external_origin = chDef.virtual_host_bin_dir,
                    binaries = bins,
                    bin_map = binMap,
                    includes = incs,
                    libdirs = libdirs,
                }
            end

            if mode == "binary" then
                if facts.deps.meta_recipe and ctx.has and ctx.has(facts.deps.meta_recipe) then
                    ctx.use(facts.deps.meta_recipe)
                end
                local bins, binMap, incs, libdirs = aggregate_subports(ctx, facts)
                local marker = util.join(ctx.prefix, facts.artifacts.meta_marker_rel)
                ctx.fs.mkdirs(util.dirname(marker))
                ctx.fs.write(marker, tostring(ctx.port_id) .. "@" .. ver)
                ctx.intent.record("meta.forward", "winsdk-binary-store", {
                    version = ver, include_dirs = #incs, lib_dirs = #libdirs, tools = #util.keys(binMap),
                }, "ok")
                return {
                    scope = "store",
                    portable = true,
                    meta = true,
                    binaries = bins,
                    bin_map = binMap,
                    includes = incs,
                    libdirs = libdirs,
                }
            end

            error("E_MODE_UNSUPPORTED: " .. tostring(ctx.port_id) .. " does not support mode '" .. tostring(mode) .. "'")
        end,
    }
end

return M
