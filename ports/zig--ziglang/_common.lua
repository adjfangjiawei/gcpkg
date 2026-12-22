-- ports/zig--ziglang/_common.lua
-- Pure behavior-only multi-mode & functional-point modular installer for Zig 0.13.0.
-- Supports portable Store `binary` (official ziglang.org verified SHA-256), `external`,
-- and 10 OS channels (`apt`/`dnf`/`pacman`/`brew`/`apk`/`zypper`/`pkg`/`winget`/`choco`/`scoop`).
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
    if not txt then error("E_PORT_MISSING_DATA_YAML: cannot read " .. tostring(p)) end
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

local function exe_ext(ctx, facts)
    local osName = (ctx.target_facts and ctx.target_facts.os) or "linux"
    local m = (facts.artifacts and facts.artifacts.exe_ext_by_os) or {}
    return m[osName] or m.default or ""
end

local function select_release(ctx, facts)
    local tgt = ctx.target_facts or {}
    local key = tostring(tgt.os or "linux") .. "-" .. tostring(tgt.arch or "x86_64")
    local rel = facts.binary_releases and facts.binary_releases[key]
    if not rel then
        error("E_BINARY_UNSUPPORTED_PLATFORM: no official Zig binary release for " .. key)
    end
    return rel, key
end

local function comp_name(ctx)
    return assert(tostring(ctx.port_id or ctx.name or ""):match("([^/]+)$"), "invalid component port id")
end

function M.component()
    return {
        resolve_inputs = function(ctx)
            local facts = load_facts(ctx)
            local rel, plat = select_release(ctx, facts)
            return { version = check_version_range(ctx, facts), component = comp_name(ctx), platform = plat, url = rel.url, sha256 = rel.sha256 }
        end,
        build = function(ctx)
            local facts = load_facts(ctx)
            check_version_range(ctx, facts)
            local cname = comp_name(ctx)
            local cspec = assert(facts.components and facts.components[cname], "missing component " .. cname)
            local rel = select_release(ctx, facts)
            local acq = ctx.use(facts.deps.source_acquire)
            local srcDir = acq.prepare({
                url = rel.url,
                sha256 = rel.sha256,
                strip = rel.strip,
                extract_paths = cspec.extract_paths,
            }, ctx.src_dir, {
                scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
                cache_dir = ctx.cache_dir,
                port_dir = ctx.port_dir,
                log = ctx.log,
            })
            if cspec.kind == "bin" then
                local ext = exe_ext(ctx, facts)
                local exe = tostring(facts.artifacts.exe_name) .. ext
                local binDir = util.join(ctx.prefix, "bin")
                local finalBin = util.join(ctx.final_prefix or ctx.prefix, "bin")
                ctx.fs.mkdirs(binDir)
                local srcExe = util.join(srcDir, exe)
                if ctx.fs.isfile(srcExe) then
                    ctx.fs.copy(srcExe, util.join(binDir, exe))
                end
                return {
                    scope = "store",
                    portable = true,
                    binaries = { finalBin },
                    bin_map = { [facts.artifacts.exe_name] = util.join(finalBin, exe) },
                    exports_link_artifacts = false,
                }
            end
            for _, relPath in ipairs(cspec.extract_paths or {}) do
                local s = util.join(srcDir, relPath)
                if ctx.fs.isdir(s) then
                    ctx.fs.copy_tree(s, util.join(ctx.prefix, relPath))
                elseif ctx.fs.isfile(s) then
                    local dst = util.join(ctx.prefix, relPath)
                    ctx.fs.mkdirs(util.dirname(dst))
                    ctx.fs.copy(s, dst)
                end
            end
            return {
                scope = "store",
                portable = true,
                exports_link_artifacts = false,
            }
        end,
        formal_install = function(ctx)
            local facts = load_facts(ctx)
            local ver = check_version_range(ctx, facts)
            local cname = comp_name(ctx)
            local cspec = assert(facts.components and facts.components[cname], "missing component " .. cname)
            local rel, plat = select_release(ctx, facts)
            ctx.use(facts.deps.source_acquire)
            ctx.sim:fetch_source(rel.url, rel.sha256, { cached = (not (ctx.faults and ctx.faults.network_down)) })

            if cspec.kind == "bin" then
                local ext = exe_ext(ctx, facts)
                local exe = tostring(facts.artifacts.exe_name) .. ext
                local binDir = util.join(ctx.prefix, "bin")
                local finalBin = util.join(ctx.final_prefix, "bin")
                ctx.fs.mkdirs(binDir)
                ctx.fs.write(util.join(binDir, exe), tostring(facts.artifacts.formal_exe_marker))
                ctx.intent.record("binary.install", "bin/" .. exe, {
                    component = cname, platform = plat, sha256 = rel.sha256, version = ver,
                }, "ok")
                return {
                    scope = "store",
                    portable = true,
                    binaries = { finalBin },
                    bin_map = { [facts.artifacts.exe_name] = util.join(finalBin, exe) },
                    exports_link_artifacts = false,
                }
            end
            for _, relPath in ipairs(cspec.extract_paths or {}) do
                local d = util.join(ctx.prefix, relPath)
                ctx.fs.mkdirs(d)
                ctx.fs.write(util.join(d, ".zig_component"), cname .. "@" .. ver)
            end
            ctx.intent.record("binary.extract", cname, {
                component = cname, platform = plat, paths = cspec.extract_paths, version = ver,
            }, "ok")
            return { scope = "store", portable = true, exports_link_artifacts = false }
        end,
    }
end

function M.meta()
    return {
        resolve_inputs = function(ctx)
            local facts = load_facts(ctx)
            return { port = ctx.port_id, mode = ctx.mode or (ctx.doc and ctx.doc.default_mode), version = check_version_range(ctx, facts) }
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
                local comp = assert(ctx.dep(facts.deps.compiler), "missing " .. tostring(facts.deps.compiler))
                return {
                    scope = "store",
                    portable = true,
                    meta = true,
                    binaries = util.deepcopy(comp.binaries or {}),
                    bin_map = util.deepcopy(comp.bin_map or {}),
                    exports_link_artifacts = false,
                }
            end
            error("E_MODE_UNSUPPORTED: " .. tostring(ctx.port_id) .. " does not support mode '" .. tostring(mode) .. "'")
        end,
        formal_install = function(ctx)
            local facts = load_facts(ctx)
            local ver = check_version_range(ctx, facts)
            local mode = ctx.mode or (ctx.doc and ctx.doc.default_mode)
            local ext = exe_ext(ctx, facts)
            local exe = tostring(facts.artifacts.exe_name) .. ext

            if mode == "external" then
                ctx.use(facts.deps.external_channel)
                if (ctx.faults and ctx.faults.host_pkg_drifted) or (ctx.target_facts and ctx.target_facts.external_present == false) then
                    error("E_EXTERNAL_TOOL_MISSING: formal host probe found no external zig binary")
                end
                local hostOrigin = facts.external.virtual_host_bin_dir
                local binDir = util.join(ctx.prefix, "bin")
                local finalBin = util.join(ctx.final_prefix, "bin")
                ctx.fs.mkdirs(binDir)
                ctx.fs.write(util.join(binDir, exe), "#!/bin/sh\nexec '" .. util.join(hostOrigin, exe) .. "' \"$@\"\n")
                ctx.intent.record("external.bind", hostOrigin, { port = ctx.port_id, version = ver, binaries = { facts.artifacts.exe_name } }, "ok")
                return {
                    scope = "system", portable = false, actual_version = ver, external_origin = hostOrigin,
                    binaries = { finalBin }, bin_map = { [facts.artifacts.exe_name] = util.join(finalBin, exe) },
                    exports_link_artifacts = false,
                }
            end

            local chDef = facts.channels and facts.channels[mode]
            if chDef then
                ctx.use(chDef.plugin)
                local pkgName = (ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.package) or chDef.package
                if ctx.faults and ctx.faults.host_pkg_drifted then
                    error("E_SYSTEM_PACKAGE_DRIFT: virtual host package '" .. tostring(pkgName) .. "' drifted")
                end
                if ctx.target_facts and ctx.target_facts.allow_host_install == false then
                    error("E_HOST_MUTATION_FORBIDDEN: installing '" .. tostring(pkgName) .. "' via " .. tostring(mode) .. " requires --allow-host-install")
                end
                local binDir = util.join(ctx.prefix, "bin")
                local finalBin = util.join(ctx.final_prefix, "bin")
                ctx.fs.mkdirs(binDir)
                ctx.fs.write(util.join(binDir, exe), "#!/bin/sh\nexec '" .. util.join(chDef.virtual_host_bin_dir, exe) .. "' \"$@\"\n")
                ctx.intent.record("channel.install", tostring(mode) .. ":" .. tostring(pkgName), { port = ctx.port_id, package = pkgName }, "ok")
                return {
                    scope = "system", portable = false, actual_version = ver, external_origin = chDef.virtual_host_bin_dir,
                    binaries = { finalBin }, bin_map = { [facts.artifacts.exe_name] = util.join(finalBin, exe) },
                    exports_link_artifacts = false,
                }
            end

            if mode == "binary" then
                local comp = assert(ctx.dep(facts.deps.compiler), "missing " .. tostring(facts.deps.compiler))
                local marker = util.join(ctx.prefix, facts.artifacts.meta_marker_rel)
                ctx.fs.mkdirs(util.dirname(marker))
                ctx.fs.write(marker, tostring(ctx.port_id) .. "@" .. ver)
                ctx.intent.record("meta.forward", facts.deps.compiler, { version = ver, mode = "binary" }, "ok")
                return {
                    scope = "store", portable = true, meta = true,
                    binaries = util.deepcopy(comp.binaries or {}),
                    bin_map = util.deepcopy(comp.bin_map or {}),
                    exports_link_artifacts = false,
                }
            end
            error("E_MODE_UNSUPPORTED: " .. tostring(ctx.port_id) .. " does not support mode '" .. tostring(mode) .. "'")
        end,
    }
end

return M
