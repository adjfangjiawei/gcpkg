-- ports/msvc--microsoft/_common.lua
-- Pure behavior-only modular installer for Microsoft Visual C++ (MSVC 19.44.35230 / VS 17.14.46 Build Tools).
-- Supports 4 installation modes:
--   1. `binary`   : Portable Store install via verified official `vs_buildtools.exe --layout` + VSIX extraction
--   2. `winget`   : Windows Package Manager channel
--   3. `choco`    : Chocolatey channel
--   4. `external` : Stage-0 host Visual Studio / Build Tools binding
-- ZERO static values in Lua: all URLs, SHA-256s, VS component IDs & layouts live in facts.yaml.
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

local function msvc_arch(ctx, facts)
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
    return assert(tostring(ctx.port_id or ctx.name or ""):match("([^/]+)$"), "E_PORT_INVALID: cannot derive MSVC component")
end

function M.component()
    return {
        resolve_inputs = function(ctx)
            local facts = load_facts(ctx)
            local cname = comp_name(ctx)
            local cspec = assert(facts.components and facts.components[cname], "missing MSVC component " .. cname)
            local bs = assert(facts.bootstrapper, "missing bootstrapper spec in facts.yaml")
            return {
                version = check_version_range(ctx, facts),
                component = cname,
                vs_component_id = cspec.vs_component_id,
                arch = msvc_arch(ctx, facts),
                url = bs.url,
                sha256 = bs.sha256,
            }
        end,

        build = function(ctx)
            local facts = load_facts(ctx)
            check_version_range(ctx, facts)
            local cname = comp_name(ctx)
            local cspec = assert(facts.components and facts.components[cname], "missing MSVC component " .. cname)
            local arch = msvc_arch(ctx, facts)
            local bs = assert(facts.bootstrapper, "missing bootstrapper spec")
            local acq = ctx.use(facts.deps.source_acquire)
            local z7 = ctx.use(facts.deps.archive_7z)
            local dlDir = acq.download({ url = bs.url, sha256 = bs.sha256 }, ctx.cache_dir, {
                scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
                log = ctx.log,
            })
            local layoutDir = util.join(ctx.build_dir, "vs-layout-" .. cname)
            local stageDir = util.join(ctx.build_dir, "vsix-stage-" .. cname)
            ctx.fs.mkdirs(layoutDir)
            ctx.fs.mkdirs(stageDir)
            if ctx.exec then
                ctx.exec({ dlDir, "--layout", layoutDir, "--add", cspec.vs_component_id, "--quiet", "--wait", "--norestart" }, { log = ctx.log })
            end
            for _, vsix in ipairs(ctx.fs.glob(util.join(layoutDir, "**", "*.vsix")) or {}) do
                z7.extract(vsix, stageDir, { log = ctx.log })
            end
            local function copy_allowlisted(names, dstDir, archHint)
                if #(names or {}) == 0 then return end
                local want = {}
                for _, n in ipairs(names) do want[tostring(n):lower()] = tostring(n) end
                ctx.fs.mkdirs(dstDir)
                for _, rel in ipairs(ctx.fs.walk_files(stageDir) or {}) do
                    local norm = tostring(rel):gsub("\\", "/")
                    local base = util.basename(norm):lower()
                    if want[base] then
                        if (not archHint) or norm:lower():find("/" .. archHint:lower() .. "/", 1, true) then
                            ctx.fs.copy(util.join(stageDir, norm), util.join(dstDir, want[base]))
                        end
                    end
                end
            end
            if cspec.kind == "bin" then
                local ext = exe_ext(ctx, facts)
                local binDir = util.join(ctx.prefix, "bin")
                local finalBin = util.join(ctx.final_prefix or ctx.prefix, "bin")
                local allow = {}
                local binMap = {}
                for _, b in ipairs(cspec.bins or {}) do
                    allow[#allow + 1] = b .. ext
                    binMap[b] = util.join(finalBin, b .. ext)
                end
                for _, dll in ipairs(cspec.support_dlls or {}) do allow[#allow + 1] = dll end
                copy_allowlisted(allow, binDir, arch)
                return { scope = "store", portable = true, binaries = { finalBin }, bin_map = binMap, exports_link_artifacts = false }
            end
            local out = { scope = "store", portable = true, includes = {}, libdirs = {}, runtime_libdirs = {} }
            if cspec.install_inc then
                copy_allowlisted(cspec.sample_headers, util.join(ctx.prefix, cspec.install_inc), nil)
                out.includes = { util.join(ctx.final_prefix or ctx.prefix, cspec.install_inc) }
            end
            if cspec.install_lib_prefix then
                copy_allowlisted(cspec.sample_libs, util.join(ctx.prefix, cspec.install_lib_prefix, arch), arch)
                out.libdirs = { util.join(ctx.final_prefix or ctx.prefix, cspec.install_lib_prefix, arch) }
            end
            if cspec.install_redist_prefix then
                copy_allowlisted(cspec.sample_dlls, util.join(ctx.prefix, cspec.install_redist_prefix, arch), arch)
                out.runtime_libdirs = { util.join(ctx.final_prefix or ctx.prefix, cspec.install_redist_prefix, arch) }
            end
            return out
        end,

        formal_install = function(ctx)
            local facts = load_facts(ctx)
            local ver = check_version_range(ctx, facts)
            local cname = comp_name(ctx)
            local cspec = assert(facts.components and facts.components[cname], "missing MSVC component " .. cname)
            local arch = msvc_arch(ctx, facts)
            local bs = assert(facts.bootstrapper, "missing bootstrapper spec")
            ctx.use(facts.deps.source_acquire)
            ctx.use(facts.deps.archive_7z)
            ctx.sim:fetch_source(bs.url, bs.sha256, { cached = (not (ctx.faults and ctx.faults.network_down)) })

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
                ctx.intent.record("vs_layout.extract_bin", cname, {
                    vs_component = cspec.vs_component_id, version = ver, arch = arch, bins = cspec.bins,
                }, "ok")
                return { scope = "store", portable = true, binaries = { finalBin }, bin_map = binMap, exports_link_artifacts = false }
            end

            local out = { scope = "store", portable = true, includes = {}, libdirs = {}, runtime_libdirs = {} }
            if cspec.install_inc then
                local dstInc = util.join(ctx.prefix, cspec.install_inc)
                ctx.fs.mkdirs(dstInc)
                for _, h in ipairs(cspec.sample_headers or {}) do
                    ctx.fs.write(util.join(dstInc, h), "/* formal MSVC " .. tostring(ver) .. " header: " .. h .. " */\n")
                end
                out.includes = { util.join(ctx.final_prefix, cspec.install_inc) }
            end
            if cspec.install_lib_prefix then
                local relLib = util.join(cspec.install_lib_prefix, arch)
                local dstLib = util.join(ctx.prefix, relLib)
                ctx.fs.mkdirs(dstLib)
                for _, lf in ipairs(cspec.sample_libs or {}) do
                    ctx.fs.write(util.join(dstLib, lf), tostring(facts.artifacts.formal_lib_marker) .. ": " .. lf .. "\n")
                end
                out.libdirs = { util.join(ctx.final_prefix, relLib) }
            end
            if cspec.install_redist_prefix then
                local relRd = util.join(cspec.install_redist_prefix, arch)
                local dstRd = util.join(ctx.prefix, relRd)
                ctx.fs.mkdirs(dstRd)
                for _, dll in ipairs(cspec.sample_dlls or {}) do
                    ctx.fs.write(util.join(dstRd, dll), tostring(facts.artifacts.formal_dll_marker))
                end
                out.runtime_libdirs = { util.join(ctx.final_prefix, relRd) }
            end
            ctx.intent.record("vs_layout.extract_component", cname, {
                vs_component = cspec.vs_component_id, version = ver, arch = arch,
            }, "ok")
            return out
        end,
    }
end

local function aggregate_subports(ctx, facts)
    local umb = (facts.artifacts and facts.artifacts.umbrella_subports) or {}
    local bins, binMap, incs, libdirs, rdirs = {}, {}, {}, {}, {}
    local function merge_dep(depId, required)
        local d = ctx.dep(depId)
        if not d then
            if required then error("E_UNDECLARED_PLUGIN_DEPENDENCY: MSVC binary umbrella requires " .. tostring(depId)) end
            return
        end
        for _, b in ipairs(d.binaries or {}) do bins[#bins + 1] = b end
        for k, v in pairs(d.bin_map or {}) do binMap[k] = v end
        for _, i in ipairs(d.includes or {}) do incs[#incs + 1] = i end
        for _, l in ipairs(d.libdirs or {}) do libdirs[#libdirs + 1] = l end
        for _, r in ipairs(d.runtime_libdirs or {}) do rdirs[#rdirs + 1] = r end
    end
    for _, depId in ipairs(umb.core or {}) do merge_dep(depId, true) end
    for _, depId in ipairs(umb.optional or {}) do merge_dep(depId, false) end
    return util.uniq(bins), binMap, util.uniq(incs), util.uniq(libdirs), util.uniq(rdirs)
end

local function populate_host_msvc_virtual(ctx, facts)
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
    local incs, libdirs, rdirs = {}, {}, {}
    for _, rel in ipairs(facts.artifacts.external_include_subdirs or {}) do
        ctx.fs.mkdirs(util.join(ctx.prefix, rel))
        incs[#incs + 1] = util.join(ctx.final_prefix, rel)
    end
    for _, rel in ipairs(facts.artifacts.external_lib_subdirs or {}) do
        ctx.fs.mkdirs(util.join(ctx.prefix, rel))
        libdirs[#libdirs + 1] = util.join(ctx.final_prefix, rel)
    end
    for _, rel in ipairs(facts.artifacts.external_runtime_libdirs or {}) do
        ctx.fs.mkdirs(util.join(ctx.prefix, rel))
        rdirs[#rdirs + 1] = util.join(ctx.final_prefix, rel)
    end
    return { finalBin }, binMap, incs, libdirs, rdirs
end

function M.meta()
    return {
        resolve_inputs = function(ctx)
            local facts = load_facts(ctx)
            return {
                port = ctx.port_id,
                mode = ctx.mode or (ctx.doc and ctx.doc.default_mode),
                version = check_version_range(ctx, facts),
                arch = msvc_arch(ctx, facts),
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
                local bins, binMap, incs, libdirs, rdirs = aggregate_subports(ctx, facts)
                return {
                    scope = "store", portable = true, meta = true,
                    binaries = bins, bin_map = binMap, includes = incs, libdirs = libdirs, runtime_libdirs = rdirs,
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
                    error("E_EXTERNAL_TOOL_MISSING: formal host probe found no external MSVC Build Tools")
                end
                local hostOrigin = facts.external.virtual_host_bin_dir
                local bins, binMap, incs, libdirs, rdirs = populate_host_msvc_virtual(ctx, facts)
                ctx.intent.record("external.bind", hostOrigin, {
                    port = ctx.port_id, version = ver, binaries = facts.artifacts.external_binaries,
                }, "ok")
                return {
                    scope = "system", portable = false, actual_version = ver, external_origin = hostOrigin,
                    binaries = bins, bin_map = binMap, includes = incs, libdirs = libdirs, runtime_libdirs = rdirs,
                }
            end

            local chDef = facts.channels and facts.channels[mode]
            if chDef then
                ctx.use(chDef.plugin)
                local pkgName = (ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.package) or chDef.package
                if ctx.faults and ctx.faults.host_pkg_drifted then
                    error("E_SYSTEM_PACKAGE_DRIFT: virtual host MSVC package '" .. tostring(pkgName) .. "' drifted")
                end
                if ctx.target_facts and ctx.target_facts.allow_host_install == false then
                    error("E_HOST_MUTATION_FORBIDDEN: installing '" .. tostring(pkgName) .. "' via " .. tostring(mode) .. " requires --allow-host-install")
                end
                local bins, binMap, incs, libdirs, rdirs = populate_host_msvc_virtual(ctx, facts)
                ctx.intent.record("channel.install", tostring(mode) .. ":" .. tostring(pkgName), {
                    port = ctx.port_id, package = pkgName, version = ver,
                }, "ok")
                return {
                    scope = "system", portable = false, actual_version = ver, external_origin = chDef.virtual_host_bin_dir,
                    binaries = bins, bin_map = binMap, includes = incs, libdirs = libdirs, runtime_libdirs = rdirs,
                }
            end

            if mode == "binary" then
                if facts.deps.meta_recipe and ctx.has and ctx.has(facts.deps.meta_recipe) then
                    ctx.use(facts.deps.meta_recipe)
                end
                local bins, binMap, incs, libdirs, rdirs = aggregate_subports(ctx, facts)
                local marker = util.join(ctx.prefix, facts.artifacts.meta_marker_rel)
                ctx.fs.mkdirs(util.dirname(marker))
                ctx.fs.write(marker, tostring(ctx.port_id) .. "@" .. ver)
                ctx.intent.record("meta.forward", "msvc-binary-store", {
                    version = ver, tools = #util.keys(binMap), include_dirs = #incs, lib_dirs = #libdirs,
                }, "ok")
                return {
                    scope = "store", portable = true, meta = true,
                    binaries = bins, bin_map = binMap, includes = incs, libdirs = libdirs, runtime_libdirs = rdirs,
                }
            end

            error("E_MODE_UNSUPPORTED: " .. tostring(ctx.port_id) .. " does not support mode '" .. tostring(mode) .. "'")
        end,
    }
end

return M
