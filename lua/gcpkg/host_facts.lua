-- gcpkg.host_facts -- Pure microkernel HostProfile probe dispatcher.
--
-- Microkernel contract:
--   Contains ZERO OS-specific commands, host file reads, runtime probing,
--   or vendor/hardware detection. All concrete probing lives in `probe.lua`
--   plugins owned by the active platform port (`core-ports/platforms/<os>/`)
--   and hardware/driver/SDK ports (`system-lib/*/probe.lua`, `<port>/probe.lua`).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local exec = require("gcpkg.exec")
local platform = require("gcpkg.platform")
local M = { _cached = nil, _extra_probed = false, _probes = {}, _port_probes_cache = {} }

local function capture_quiet(argv, allowNonZero)
    local ok, out, code = pcall(exec.capture, argv, { toolchain = false })
    if ok and type(out) == "string" and (allowNonZero or code == 0) then
        return out
    end
    return nil
end

--- Register a runtime host probe callback.
function M.register_probe(name, fn)
    M._probes[tostring(name)] = fn
    M._cached = nil
    M._extra_probed = false
end

-- Discover all `probe.lua` plugins dynamically across active port roots:
--   `<root>/<pkg>/probe.lua`, `<root>/abi/<pkg>/probe.lua`, `<root>/system-lib/<pkg>/probe.lua`
local function discover_port_probes(roots)
    local okP, portMod = pcall(require, "gcpkg.port")
    local searchRoots = roots
    if not searchRoots and okP and portMod then
        searchRoots = (portMod.get_roots and portMod.get_roots()) or (portMod.default_roots and portMod.default_roots()) or {}
    end
    if okP and portMod and portMod.expand_roots then
        searchRoots = portMod.expand_roots(searchRoots or {})
    end
    local key = table.concat(searchRoots or {}, "\0")
    if M._port_probes_cache[key] then
        return M._port_probes_cache[key]
    end
    local out, seen = {}, {}
    local platProbe = platform.probe_plugin(nil, searchRoots)
    if type(platProbe) == "table" then
        seen[platProbe] = true
        out[#out + 1] = platProbe
    end
    local function scan_dir(dir)
        if not fs.isdir(dir) then return end
        local entries = fs.listdir(dir) or {}
        table.sort(entries)
        for _, entry in ipairs(entries) do
            if entry:sub(1, 1) ~= "." and entry:sub(1, 1) ~= "_" then
                local probeFile = util.join(dir, entry, "probe.lua")
                if fs.isfile(probeFile) and not seen[probeFile] then
                    local ok, mod = pcall(gcpkg.sys.loadchunk, probeFile)
                    if ok and type(mod) == "table" then
                        seen[probeFile] = true
                        out[#out + 1] = mod
                    end
                end
            end
        end
    end
    for _, root in ipairs(searchRoots or {}) do
        scan_dir(root)
        local nsDir = util.join(root, "system-lib")
        if fs.isdir(nsDir) then scan_dir(nsDir) end
    end
    table.sort(out, function(a, b)
        local pa = tonumber(a.priority) or 100
        local pb = tonumber(b.priority) or 100
        if pa ~= pb then return pa < pb end
        return tostring(a.name or "") < tostring(b.name or "")
    end)
    M._port_probes_cache[key] = out
    return out
end

function M.port_probes(roots)
    return discover_port_probes(roots)
end

function M.reset()
    M._cached = nil
    M._extra_probed = false
    M._port_probes_cache = {}
end

--- Collect structured `HostProfile` by dispatching to registered probe plugins.
function M.collect(opts)
    opts = opts or {}
    local helpers = { capture_quiet = capture_quiet, roots = opts.roots }
    local probes = discover_port_probes(opts.roots)
    if M._cached and not opts.refresh then
        if not opts.skip_gpu and not M._extra_probed then
            for _, plugin in ipairs(probes) do
                if not plugin.is_core_probe and type(plugin.probe) == "function" then
                    pcall(plugin.probe, M._cached, helpers)
                end
            end
            M._extra_probed = true
        end
        return M._cached
    end

    local facts = {
        schema = 1,
        os = tostring(gcpkg.sys.os() or ""):lower(),
        arch = tostring(gcpkg.sys.arch() or ""):lower(),
        gpu = {},
        extra = {},
    }

    -- Always run core host probes (OS/CPU/libc/runtime facts)
    for _, plugin in ipairs(probes) do
        if plugin.is_core_probe and type(plugin.probe) == "function" then
            pcall(plugin.probe, facts, helpers)
        end
    end

    M._extra_probed = false
    if not opts.skip_gpu then
        for _, plugin in ipairs(probes) do
            if not plugin.is_core_probe and type(plugin.probe) == "function" then
                pcall(plugin.probe, facts, helpers)
            end
        end
        M._extra_probed = true
    end

    for _, name in ipairs(util.keys(M._probes)) do
        pcall(M._probes[name], facts, name)
    end

    M._cached = facts
    return facts
end

--- Compact serializable summary delegated to probe plugins.
function M.compact(facts)
    facts = facts or M.collect()
    local out = {
        os = facts.os,
        arch = facts.arch,
        gpu = facts.gpu,
        extra = facts.extra,
    }
    for _, plugin in ipairs(discover_port_probes()) do
        if type(plugin.compact) == "function" then
            pcall(plugin.compact, facts, out)
        end
    end
    return out
end

--- Human-readable summary aggregated from probe plugins.
function M.format_summary(facts)
    facts = facts or M.collect()
    local lines = {}
    for _, plugin in ipairs(discover_port_probes()) do
        if type(plugin.format_summary) == "function" then
            local ok, s = pcall(plugin.format_summary, facts)
            if ok and type(s) == "string" and s ~= "" then
                lines[#lines + 1] = s
            end
        end
    end
    if #lines == 0 then
        lines[1] = "os/arch      : " .. tostring(facts.os) .. "/" .. tostring(facts.arch)
    end
    return table.concat(lines, "\n")
end

return M
