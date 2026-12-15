-- Pure behavior-only multi-mode CLI port build engine (ZERO static values in Lua!).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")
local version = require("gcpkg.version")

local function load_macros(ctx)
    local p = util.join(ctx.port_dir or ".", "platform_macros.yaml")
    local txt = ctx.fs and ctx.fs.read(p) or nil
    if not txt then error("E_PORT_MISSING_DATA_YAML: failed to read " .. tostring(p)) end
    return yaml.parse(txt) or {}
end

local function check_version_range(ctx, macros)
    local ver = tostring(ctx.version or macros.version or "")
    local rng = macros.version_range or (ctx.doc and ctx.doc.version_range)
    if ver ~= "" and rng and not version.satisfies(ver, rng) then
        error("E_VERSION_OUT_OF_RANGE: " .. tostring(ctx.port_id) .. " version " .. ver .. " outside " .. tostring(rng))
    end
    return ver
end

local function stage_host_bins(ctx, macros, hostOrigin)
    local art = macros.artifacts or {}
    local defs = macros.abi_defaults or {}
    local osName = (ctx.target_facts and ctx.target_facts.os) or defs.default_os or "linux"
    local extMap = art.exe_ext_by_os or {}
    local exeExt = extMap[osName] or extMap.default or ""
    local binDir, finalBin = util.join(ctx.prefix, "bin"), util.join(ctx.final_prefix, "bin")
    ctx.fs.mkdirs(binDir)
    local binMap = {}
    for _, bName in ipairs(art.binaries or {}) do
        local exe = tostring(bName) .. exeExt
        ctx.fs.write(util.join(binDir, exe), "#!/bin/sh\nexec '" .. util.join(hostOrigin, exe) .. "' \"$@\"\n")
        binMap[bName] = util.join(finalBin, exe)
    end
    return { finalBin }, binMap
end

return {
    resolve_inputs = function(ctx)
        local macros = load_macros(ctx)
        local src = macros.source or {}
        return {
            port = ctx.port_id,
            mode = ctx.mode or (ctx.doc and ctx.doc.default_mode),
            version = check_version_range(ctx, macros),
            url = src.url,
            sha256 = src.sha256,
        }
    end,
    build = function(ctx)
        local macros = load_macros(ctx)
        check_version_range(ctx, macros)
        local mode = ctx.mode or (ctx.doc and ctx.doc.default_mode)
        if mode == "external" then
            return ctx.use((macros.deps or {}).external_channel).bind_external(ctx, (ctx.mode_def and ctx.mode_def.probe) or {})
        end
        if ctx.mode_def and type(ctx.mode_def.channel) == "table" and ctx.mode_def.channel.provider then
            local ch = ctx.use(ctx.mode_def.channel.provider)
            local installFn = ch.install or ch.install_pkg
            return installFn(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
        end
        if mode == "source" then
            return ctx.use((macros.deps or {}).recipe).atomic.build_cli(ctx, macros, "cli")
        end
        error("E_MODE_UNSUPPORTED: " .. tostring(ctx.port_id) .. " does not support mode '" .. tostring(mode) .. "'")
    end,
    formal_install = function(ctx)
        local macros = load_macros(ctx)
        local ver = check_version_range(ctx, macros)
        local mode = ctx.mode or (ctx.doc and ctx.doc.default_mode)
        if mode == "external" then
            ctx.use((macros.deps or {}).external_channel)
            if (ctx.faults and ctx.faults.host_pkg_drifted) or (ctx.target_facts and ctx.target_facts.external_present == false) then
                error("E_EXTERNAL_TOOL_MISSING: formal host probe found no external binary for " .. tostring(ctx.port_id))
            end
            local origin = tostring((macros.external or {}).virtual_host_bin_dir or "/__gcpkg_sim__/host/bin")
            local bins, binMap = stage_host_bins(ctx, macros, origin)
            ctx.intent.record("external.bind", origin, { port = ctx.port_id, version = ver }, "ok")
            return { scope = "system", portable = false, actual_version = ver, external_origin = origin, binaries = bins, bin_map = binMap, exports_link_artifacts = false }
        end
        if ctx.mode_def and type(ctx.mode_def.channel) == "table" and ctx.mode_def.channel.provider then
            ctx.use(ctx.mode_def.channel.provider)
            local pkgName = ctx.mode_def.channel.package or tostring(ctx.port_id)
            if ctx.faults and ctx.faults.host_pkg_drifted then
                error("E_SYSTEM_PACKAGE_DRIFT: virtual host package '" .. tostring(pkgName) .. "' drifted")
            end
            if ctx.mode_def.mutates_host and ctx.target_facts and ctx.target_facts.allow_host_install == false then
                error("E_HOST_MUTATION_FORBIDDEN: installing '" .. tostring(pkgName) .. "' requires --allow-host-install")
            end
            local origin = tostring((macros.external or {}).virtual_host_bin_dir or "/__gcpkg_sim__/host/bin")
            local bins, binMap = stage_host_bins(ctx, macros, origin)
            ctx.intent.record("channel.install", tostring(mode) .. ":" .. tostring(pkgName), { package = pkgName, version = ver }, "ok")
            return { scope = "system", portable = false, actual_version = ver, external_origin = origin, binaries = bins, bin_map = binMap, exports_link_artifacts = false }
        end
        if mode == "source" then
            return ctx.use((macros.deps or {}).recipe).atomic.formal_cli(ctx, macros, "cli")
        end
        error("E_MODE_UNSUPPORTED: " .. tostring(ctx.port_id) .. " does not support mode '" .. tostring(mode) .. "'")
    end,
}
