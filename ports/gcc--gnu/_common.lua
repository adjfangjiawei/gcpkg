-- ports/gcc--gnu/_common.lua
-- Pure behavior-only component factory (Red Line 5: ZERO static values in Lua).
-- Static truth: facts.yaml (components, extract_paths, dependency edges) and
-- platform_macros.yaml (compile face, defaults, third-party boundary rulings).
-- Compile/link pipelines delegate to plugins/recipe/atomic.lua (audit gate 172):
--   kind lib  -> atomic.build_atomic_lib  (real multi-TU compile + ar archive)
--   kind tool -> atomic.build_atomic_exe  (real multi-TU compile + link)
--   kind data -> source-payload staging   (generator sources are data atoms; their
--               real-compile proof lives in tools/verify/gcc_flat_buildcheck.py)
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

local function load_yaml(ctx, rel)
    local p = util.join(family_dir_for(ctx), rel)
    local txt = ctx.fs and ctx.fs.read(p) or nil
    if not txt then error("E_PORT_MISSING_DATA_YAML: failed to read " .. tostring(p)) end
    return yaml.parse(txt) or {}
end

local function load_facts(ctx) return load_yaml(ctx, "facts.yaml") end

local function atomic_of(ctx, macros)
    return ctx.use((macros.deps or {}).recipe).atomic
end

local function check_version_range(ctx, facts)
    local ver = tostring(ctx.version or facts.version or "")
    local rng = facts.version_range or (ctx.doc and ctx.doc.version_range)
    if ver ~= "" and rng and not version.satisfies(ver, rng) then
        error("E_VERSION_OUT_OF_RANGE: " .. tostring(ctx.port_id) .. " version " .. ver .. " outside " .. tostring(rng))
    end
    return ver
end

local function exe_ext(ctx, facts, macros)
    local osName = (ctx.target_facts and ctx.target_facts.os)
        or ((macros.abi_defaults or {}).default_os)
    local m = (facts.artifacts and facts.artifacts.exe_ext_by_os) or {}
    return m[osName] or m.default or ""
end

local function comp_name(ctx)
    return assert(tostring(ctx.port_id or ctx.name or ""):match("([^/]+)$"), "E_PORT_INVALID: cannot derive GCC component")
end

local function stage_bins(ctx, facts, macros, binList, hostOrigin)
    local ext = exe_ext(ctx, facts, macros)
    local binDir = util.join(ctx.prefix, "bin")
    local finalBin = util.join(ctx.final_prefix, "bin")
    local binMap, exportedBins = {}, {}
    if #(binList or {}) > 0 then
        ctx.fs.mkdirs(binDir)
        exportedBins[1] = finalBin
        for _, b in ipairs(binList) do
            local fn = b .. ext
            local body = hostOrigin and ("#!/bin/sh\nexec '" .. util.join(hostOrigin, fn) .. "' \"$@\"\n")
                or tostring(facts.artifacts.formal_exe_marker)
            ctx.fs.write(util.join(binDir, fn), body)
            binMap[b] = util.join(finalBin, fn)
        end
    end
    return exportedBins, binMap
end

local function stage_libs(ctx, facts, cspec)
    local incs, libdirs = {}, {}
    for _, rel in ipairs(cspec.include_subdirs or {}) do
        ctx.fs.mkdirs(util.join(ctx.prefix, rel))
        incs[#incs + 1] = util.join(ctx.final_prefix, rel)
    end
    for _, rel in ipairs(cspec.lib_subdirs or {}) do
        ctx.fs.mkdirs(util.join(ctx.prefix, rel))
        libdirs[#libdirs + 1] = util.join(ctx.final_prefix, rel)
    end
    for _, rel in ipairs(cspec.virtual_files or {}) do
        local p = util.join(ctx.prefix, rel)
        if not ctx.fs.isfile(p) then
            ctx.fs.mkdirs(util.dirname(p))
            ctx.fs.write(p, tostring(facts.artifacts.formal_lib_marker))
        end
    end
    return incs, libdirs
end

local function strip_and_guard_vendored(ctx, srcDir, srcs, excludeList, ownedPaths)
    if #(excludeList or {}) == 0 then return srcs end
    for _, ex in ipairs(excludeList) do
        local exPath = util.join(srcDir, ex)
        if ctx.fs.isdir(exPath) or ctx.fs.isfile(exPath) then
            ctx.fs.rm(exPath)
        end
    end
    -- Ownership guard: a component may never CLAIM (extract_paths) code that lives in an
    -- excluded third-party tree (ATOMIC §2.1). Broad directory extracts may drag excluded
    -- subtrees in; those are discarded below, not an error.
    for _, o in ipairs(ownedPaths or {}) do
        local norm = tostring(o):gsub("\\", "/")
        for _, ex in ipairs(excludeList) do
            local nex = tostring(ex):gsub("\\", "/"):gsub("/+$", "")
            if norm == nex or norm:sub(1, #nex + 1) == (nex .. "/") then
                error("E_VENDORED_THIRD_PARTY: component claims forbidden vendored GCC tree '" .. nex .. "' in " .. tostring(ctx.port_id))
            end
        end
    end
    local out = {}
    for _, s in ipairs(srcs or {}) do
        local norm = tostring(s):gsub("\\", "/")
        local dropped = false
        for _, ex in ipairs(excludeList) do
            local nex = tostring(ex):gsub("\\", "/"):gsub("/+$", "")
            if norm:find("/" .. nex .. "/", 1, true) or norm:sub(1, #nex + 1) == (nex .. "/") then
                dropped = true
                break
            end
        end
        if not dropped then out[#out + 1] = s end
    end
    return out
end

-- Behavior glue: component TUs — upstream sub-package manifest first (platform_macros.yaml
-- component_build), dynamic walk as fallback.
local function collect_tus(ctx, srcDir, cspec, macros, cname)
    local root = util.join(srcDir, cspec.subdir)
    local man = (macros.component_build or {})[cname or ""]
    if man and type(man.sources) == "table" then
        local out = {}
        for _, rel in ipairs(man.sources) do out[#out + 1] = util.join(root, rel) end
        return out
    end
    local exts = {}
    for _, e in ipairs((macros.compile or {}).source_exts or {}) do exts[#exts + 1] = e:gsub("%.", "%%.") .. "$" end
    if #exts == 0 then exts = { "%.cc$", "%.c$" } end
    local out = {}
    for _, rel in ipairs((ctx.fs.walk_files and ctx.fs.walk_files(root)) or {}) do
        for _, pat in ipairs(exts) do
            if rel:match(pat) then out[#out + 1] = util.join(root, rel); break end
        end
    end
    return out
end

-- Behavior glue: component-level compile face. Explicit facts.components.*.defines
-- win; otherwise a kind lib carries the base define set and a tool stays clean.
local function build_defines(cspec, macros, isLib)
    if type(cspec.defines) == "table" then
        local out = {}
        for _, d in ipairs(cspec.defines) do out[#out + 1] = d end
        return out
    end
    local out = {}
    if isLib then
        for _, d in ipairs((macros.defines or {}).base or {}) do out[#out + 1] = d end
        if (cspec.compile_role or "") == "generator" then
            for _, d in ipairs((macros.defines or {}).generator or {}) do out[#out + 1] = d end
        end
    end
    return out
end

local function build_cflags(macros, osName)
    local out = {}
    if osName ~= "windows" then
        for _, f in ipairs((macros.cflags or {}).posix or {}) do out[#out + 1] = f end
        local std = (macros.language_std or {}).cxx
        if std then out[#out + 1] = std end
    else
        for _, f in ipairs((macros.cflags or {}).windows or {}) do out[#out + 1] = f end
    end
    return out
end

-- Behavior glue: render the configure-substitute host config (data: platform_macros.yaml
-- rendered_headers) plus a version-derived bversion.h into a private include dir.
local function render_private_headers(ctx, macros, facts, privDir)
    ctx.fs.mkdirs(privDir)
    local rh = macros.rendered_headers or {}
    local cfg = rh.config_h
    if cfg then
        local lines = { "#ifndef " .. tostring(cfg.guard), "#define " .. tostring(cfg.guard) }
        for name, val in pairs(cfg.defines or {}) do
            lines[#lines + 1] = "#define " .. tostring(name) .. " " .. tostring(val)
        end
        for _, hdr in ipairs(rh.config_h_includes or {}) do
            lines[#lines + 1] = "#include <" .. tostring(hdr) .. ">"
        end
        lines[#lines + 1] = "#endif"
        local body = table.concat(lines, "\n") .. "\n"
        for _, alias in ipairs(rh.also_as or { "config.h" }) do
            ctx.fs.write(util.join(privDir, alias), body)
        end
    end
    local maj, min = tostring(facts.version or ""):match("^(%d+)%.(%d+)")
    if maj then
        ctx.fs.write(util.join(privDir, "bversion.h"),
            "#define BUILDING_GCC_MAJOR " .. maj .. "\n#define BUILDING_GCC_MINOR " .. min .. "\n")
    end
    return privDir
end

function M.component()
    return {
        resolve_inputs = function(ctx)
            local facts = load_facts(ctx)
            local src = facts.source or {}
            return {
                version = check_version_range(ctx, facts),
                component = comp_name(ctx),
                url = src.url,
                sha256 = src.sha256,
            }
        end,

        build = function(ctx)
            local facts = load_facts(ctx)
            local macros = load_yaml(ctx, "platform_macros.yaml")
            check_version_range(ctx, facts)
            local cname = comp_name(ctx)
            local cspec = assert(facts.components and facts.components[cname], "missing GCC component " .. cname)
            local cc = ctx.use(facts.deps.cc_bootstrap)
            local ht = ctx.use(facts.deps.http_tar)
            local src = facts.source or {}
            local extractList = {}
            for _, rel in ipairs((macros.acquire or {}).shared_extract_paths or {}) do extractList[#extractList + 1] = rel end
            for _, rel in ipairs(cspec.extract_paths or {}) do extractList[#extractList + 1] = rel end
            local srcDir = ht.prepare({
                url = src.url,
                sha256 = src.sha256,
                strip = src.strip,
                extract_paths = extractList,
                exclude_paths = src.exclude_paths,
            }, ctx.src_dir, {
                scope = ctx,
                fs = ctx.fs,
                offline = ctx.offline,
                cache_dir = ctx.cache_dir,
                log = ctx.log,
            })
            local tus = collect_tus(ctx, srcDir, cspec, macros, cname)
            tus = strip_and_guard_vendored(ctx, srcDir, tus, src.exclude_paths, cspec.extract_paths)
            local atomic = atomic_of(ctx, macros)
            local osName = (ctx.target_facts and ctx.target_facts.os) or ((macros.abi_defaults or {}).default_os)
            local privDir = render_private_headers(ctx, macros, facts, util.join(ctx.build_dir, "priv_include"))
            local bins, binMap = {}, {}
            if cspec.kind == "lib" and #(cspec.virtual_files or {}) > 0 and #tus > 0 then
                -- Real static archive via the atomic compile pipeline (gate 172).
                local libBase = tostring(cspec.virtual_files[1]):match("([^/]+)%.a$") or cname
                libBase = libBase:gsub("^lib", "")
                local res = atomic.build_atomic_lib(ctx, {
                    lib_name = libBase,
                    sources = tus,
                    defines = build_defines(cspec, macros, true),
                    cflags = build_cflags(macros, osName),
                    include_dirs = { privDir, util.join(srcDir, cspec.subdir), util.join(srcDir, "include") },
                    languages = "CXX C",
                    work_subdir = cname,
                })
                local vf = util.join(ctx.prefix, cspec.virtual_files[1])
                ctx.fs.mkdirs(util.dirname(vf))
                if res and res.path and ctx.fs.isfile(res.path) then
                    ctx.fs.copy(res.path, vf)
                end
            elseif #(cspec.binaries or {}) > 0 then
                local ext = exe_ext(ctx, facts, macros)
                local binDir = util.join(ctx.prefix, "bin")
                local finalBin = util.join(ctx.final_prefix or ctx.prefix, "bin")
                ctx.fs.mkdirs(binDir)
                bins[1] = finalBin
                for _, b in ipairs(cspec.binaries) do
                    local outExe = util.join(binDir, b .. ext)
                    if #tus > 0 then
                        atomic.build_atomic_exe(ctx, {
                            exe_name = b,
                            sources = tus,
                            defines = build_defines(cspec, macros, false),
                            cflags = build_cflags(macros, osName),
                            include_dirs = { privDir, util.join(srcDir, cspec.subdir), util.join(srcDir, "include") },
                            languages = "CXX C",
                            work_subdir = cname,
                            prefix = ctx.prefix,
                        })
                    end
                    binMap[b] = util.join(finalBin, b .. ext)
                end
            end
            local incs, libdirs = stage_libs(ctx, facts, cspec)
            return {
                scope = "store", portable = true, linkage = (cspec.kind == "lib") and "shared" or nil,
                binaries = bins, bin_map = binMap, includes = incs, libdirs = libdirs, runtime_libdirs = libdirs,
                libs = cspec.libs or {}, exports_link_artifacts = (cspec.kind ~= "tool"),
            }
        end,

        formal_install = function(ctx)
            local facts = load_facts(ctx)
            local macros = load_yaml(ctx, "platform_macros.yaml")
            local ver = check_version_range(ctx, facts)
            local cname = comp_name(ctx)
            local cspec = assert(facts.components and facts.components[cname], "missing GCC component " .. cname)
            ctx.use(facts.deps.cc_bootstrap)
            ctx.use(facts.deps.http_tar)
            local src = facts.source or {}
            ctx.sim:fetch_source(src.url, src.sha256, { cached = (not (ctx.faults and ctx.faults.network_down)) })
            local bins, binMap = stage_bins(ctx, facts, macros, cspec.binaries, nil)
            local incs, libdirs = stage_libs(ctx, facts, cspec)
            ctx.intent.record("atomic.compile", "gcc/" .. cname, {
                component = cname,
                version = ver,
                subdir = cspec.subdir,
                sha256 = src.sha256,
                exclude_paths = src.exclude_paths or {},
                isolation_flags = facts.configure_isolation_flags or {},
            }, "ok")
            return {
                scope = "store", portable = true, linkage = (cspec.kind == "lib") and "shared" or nil,
                binaries = bins, bin_map = binMap, includes = incs, libdirs = libdirs, runtime_libdirs = libdirs,
                libs = cspec.libs or {}, exports_link_artifacts = (cspec.kind ~= "tool"),
            }
        end,
    }
end

local function aggregate_subports(ctx, facts, isFormal)
    local umb = (facts.artifacts and facts.artifacts.umbrella_subports) or {}
    local bins, binMap, incs, libdirs, rdirs = {}, {}, {}, {}, {}
    local function merge_dep(depId, required)
        local d = ctx.dep(depId)
        if not d then
            if required then error("E_UNDECLARED_PLUGIN_DEPENDENCY: GCC source umbrella requires " .. tostring(depId)) end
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
    if isFormal then
        for _, rel in ipairs(facts.artifacts.external_runtime_files or {}) do
            local p = util.join(ctx.prefix, rel)
            ctx.fs.mkdirs(util.dirname(p))
            ctx.fs.write(p, tostring(facts.artifacts.formal_lib_marker))
        end
        libdirs[#libdirs + 1] = util.join(ctx.final_prefix, "lib")
        rdirs[#rdirs + 1] = util.join(ctx.final_prefix, "lib")
    else
        for _, rel in ipairs(facts.artifacts.external_runtime_files or {}) do
            local bn = util.basename(rel)
            for _, srcDir in ipairs(rdirs) do
                local cand = util.join(srcDir, bn)
                if ctx.fs.isfile(cand) then
                    local dst = util.join(ctx.prefix, rel)
                    ctx.fs.mkdirs(util.dirname(dst))
                    ctx.fs.copy(cand, dst)
                    libdirs[#libdirs + 1] = util.join(ctx.final_prefix or ctx.prefix, "lib")
                    rdirs[#rdirs + 1] = util.join(ctx.final_prefix or ctx.prefix, "lib")
                    break
                end
            end
        end
    end
    return util.uniq(bins), binMap, util.uniq(incs), util.uniq(libdirs), util.uniq(rdirs)
end

local function stage_host_runtime_files(ctx, facts)
    for _, rel in ipairs(facts.artifacts.external_runtime_files or {}) do
        local p = util.join(ctx.prefix, rel)
        ctx.fs.mkdirs(util.dirname(p))
        ctx.fs.write(p, tostring(facts.artifacts.formal_lib_marker))
    end
    return { util.join(ctx.final_prefix, "lib") }
end

function M.meta()
    return {
        resolve_inputs = function(ctx)
            local facts = load_facts(ctx)
            local src = facts.source or {}
            return {
                version = check_version_range(ctx, facts),
                url = src.url,
                sha256 = src.sha256,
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
            if mode == "source" then
                if facts.deps.meta_recipe and ctx.has and ctx.has(facts.deps.meta_recipe) then ctx.use(facts.deps.meta_recipe) end
                local bins, binMap, incs, libdirs, rdirs = aggregate_subports(ctx, facts, false)
                return {
                    scope = "store", portable = true, meta = true,
                    binaries = bins, bin_map = binMap, includes = incs, libdirs = libdirs, runtime_libdirs = rdirs,
                    exports_link_artifacts = false,
                }
            end
            error("E_MODE_UNSUPPORTED: " .. tostring(ctx.port_id) .. " does not support mode '" .. tostring(mode) .. "'")
        end,

        formal_install = function(ctx)
            local facts = load_facts(ctx)
            local macros = load_yaml(ctx, "platform_macros.yaml")
            local ver = check_version_range(ctx, facts)
            local mode = ctx.mode or (ctx.doc and ctx.doc.default_mode)

            if mode == "external" then
                ctx.use(facts.deps.external_channel)
                if (ctx.faults and ctx.faults.host_pkg_drifted) or (ctx.target_facts and ctx.target_facts.external_present == false) then
                    error("E_EXTERNAL_TOOL_MISSING: formal host probe found no external GCC toolchain")
                end
                local bins, binMap = stage_bins(ctx, facts, macros, facts.artifacts.external_binaries, facts.external.virtual_host_bin_dir)
                local rdirs = stage_host_runtime_files(ctx, facts)
                ctx.intent.record("external.bind", facts.external.virtual_host_bin_dir, {
                    port = ctx.port_id, version = ver, binaries = facts.artifacts.external_binaries,
                }, "ok")
                return {
                    scope = "system", portable = false, actual_version = ver, external_origin = facts.external.virtual_host_bin_dir,
                    binaries = bins, bin_map = binMap, libdirs = rdirs, runtime_libdirs = rdirs,
                    exports_link_artifacts = false,
                }
            end

            local chDef = facts.channels and facts.channels[mode]
            if chDef then
                ctx.use(chDef.plugin)
                local pkgName = (ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.package) or chDef.package
                if ctx.faults and ctx.faults.host_pkg_drifted then
                    error("E_SYSTEM_PACKAGE_DRIFT: virtual host GCC package '" .. tostring(pkgName) .. "' drifted")
                end
                if ctx.target_facts and ctx.target_facts.allow_host_install == false then
                    error("E_HOST_MUTATION_FORBIDDEN: installing '" .. tostring(pkgName) .. "' via " .. tostring(mode) .. " requires --allow-host-install")
                end
                local bins, binMap = stage_bins(ctx, facts, macros, facts.artifacts.external_binaries, chDef.virtual_host_bin_dir)
                local rdirs = stage_host_runtime_files(ctx, facts)
                ctx.intent.record("channel.install", tostring(mode) .. ":" .. tostring(pkgName), {
                    port = ctx.port_id, package = pkgName, version = ver,
                }, "ok")
                return {
                    scope = "system", portable = false, actual_version = ver, external_origin = chDef.virtual_host_bin_dir,
                    binaries = bins, bin_map = binMap, libdirs = rdirs, runtime_libdirs = rdirs,
                    exports_link_artifacts = false,
                }
            end

            if mode == "source" then
                if facts.deps.meta_recipe and ctx.has and ctx.has(facts.deps.meta_recipe) then ctx.use(facts.deps.meta_recipe) end
                local bins, binMap, incs, libdirs, rdirs = aggregate_subports(ctx, facts, true)
                local marker = util.join(ctx.prefix, facts.artifacts.meta_marker_rel)
                ctx.fs.mkdirs(util.dirname(marker))
                ctx.fs.write(marker, tostring(ctx.port_id) .. "@" .. ver)
                ctx.intent.record("meta.forward", "gcc-source-store", { version = ver, tools = #util.keys(binMap) }, "ok")
                return {
                    scope = "store", portable = true, meta = true,
                    binaries = bins, bin_map = binMap, includes = incs, libdirs = libdirs, runtime_libdirs = rdirs,
                    exports_link_artifacts = false,
                }
            end

            error("E_MODE_UNSUPPORTED: " .. tostring(ctx.port_id) .. " does not support mode '" .. tostring(mode) .. "'")
        end,
    }
end

return M
