-- gcpkg.abi -- 100% Pure Multi-Axis ABI Algebra Engine (Boundary #63).
--
-- Microkernel purity invariant:
--   ZERO hardcoded OS, architecture, ELF/Mach-O/PE, libc, stdlib, GPU, Ring,
--   driver_binding, rpaths, interps, or surface concepts!
--   Every ABI dimension is contributed dynamically by installed plugins inside
--   the active `scope(P)` via `abi_axes`:
--     {
--       name             = "axis_id",
--       priority         = 100,
--       probe_host       = function(scope, opts) -> factTable end,
--       inspect_artifact = function(scope, target, opts) -> factTable end,
--       slot_key_part    = function(facts) -> string|nil end,
--       compare_host     = function(artFacts, hostFacts, manifest, opts) -> diagList end,
--       compare_graph    = function(nodeA, nodeB, opts) -> diagList end,
--       needs_relocate   = function(manifest, targetHost) -> bool, string end,
--     }
local util = require("gcpkg.util")
local M = {}

local function get_axes(scope)
    if not scope or type(scope.abi_axes) ~= "function" then
        return {}
    end
    return scope:abi_axes() or {}
end

-- Probe the current host environment by invoking every axis registered in `scope`.
function M.probe_host(scope, opts)
    opts = opts or {}
    local facts = {
        axes = {},
    }
    for _, entry in ipairs(get_axes(scope)) do
        local ax = entry.impl
        if type(ax.probe_host) == "function" then
            local res = ax.probe_host(scope, opts)
            if type(res) == "table" then
                facts.axes[entry.name] = res
                for k, v in pairs(res) do
                    if facts[k] == nil then facts[k] = v end
                end
            end
        end
    end
    return facts
end

-- Inspect an installed prefix / artifact directory using every axis registered in `scope`.
function M.inspect_artifact(scope, target, opts)
    opts = opts or {}
    local facts = {
        axes = {},
    }
    for _, entry in ipairs(get_axes(scope)) do
        local ax = entry.impl
        if type(ax.inspect_artifact) == "function" then
            local res = ax.inspect_artifact(scope, target, opts)
            if type(res) == "table" then
                facts.axes[entry.name] = res
                for k, v in pairs(res) do
                    if facts[k] == nil then facts[k] = v end
                end
            end
        end
    end
    return facts
end

-- Synthesize a canonical deterministic ABI slot key digest from all active axes
-- in `scope` (never hardcoded `<os>-<arch>-<libc>-<stdlib>`!).
function M.slot_key_part(scope, facts)
    facts = facts or {}
    local parts = {}
    for _, entry in ipairs(get_axes(scope)) do
        local ax = entry.impl
        local axisFacts = (type(facts.axes) == "table" and facts.axes[entry.name]) or facts
        local val = nil
        if type(ax.slot_key_part) == "function" then
            val = ax.slot_key_part(axisFacts, facts)
        end
        if val ~= nil and tostring(val) ~= "" then
            parts[#parts + 1] = entry.name .. "=" .. tostring(val)
        end
    end
    if #parts == 0 then
        -- Fallback deterministic canonical hash of any provided flat facts.
        for _, k in ipairs(util.keys(facts)) do
            if k ~= "axes" and type(facts[k]) ~= "table" then
                parts[#parts + 1] = tostring(k) .. "=" .. tostring(facts[k])
            end
        end
    end
    local canonical = table.concat(parts, "|")
    return canonical, util.short_hash(canonical, 12)
end

-- Compare an artifact's `manifest.abi` against `hostFacts` across all active axes.
-- Returns `{ compatible = bool, errors = {...}, warnings = {...} }`.
function M.compare_host(scope, manifest, hostFacts, opts)
    opts = opts or {}
    local errors = {}
    local warnings = {}
    local artAbi = (type(manifest) == "table" and type(manifest.abi) == "table") and manifest.abi or {}
    hostFacts = type(hostFacts) == "table" and hostFacts or {}

    for _, entry in ipairs(get_axes(scope)) do
        local ax = entry.impl
        if type(ax.compare_host) == "function" then
            local aFacts = (type(artAbi.axes) == "table" and artAbi.axes[entry.name]) or artAbi
            local hFacts = (type(hostFacts.axes) == "table" and hostFacts.axes[entry.name]) or hostFacts
            local diags = ax.compare_host(aFacts, hFacts, manifest, opts)
            if type(diags) == "table" then
                for _, d in ipairs(diags) do
                    local msg = type(d) == "table" and (d.code and (d.code .. ": " .. tostring(d.message or "")) or tostring(d.message or "")) or tostring(d)
                    local sev = type(d) == "table" and d.severity or "error"
                    if sev == "warn" or sev == "warning" then
                        warnings[#warnings + 1] = msg
                    else
                        errors[#errors + 1] = msg
                    end
                end
            end
        end
    end

    return {
        compatible = (#errors == 0),
        errors = errors,
        warnings = warnings,
    }
end

-- Pairwise / graph-wide ABI consistency check across nodes in a link closure.
function M.compare_graph(scope, nodes, opts)
    opts = opts or {}
    local errors = {}
    local warnings = {}
    nodes = nodes or {}

    for _, entry in ipairs(get_axes(scope)) do
        local ax = entry.impl
        if type(ax.compare_graph) == "function" then
            local diags = ax.compare_graph(nodes, opts)
            if type(diags) == "table" then
                for _, d in ipairs(diags) do
                    local msg = type(d) == "table" and (d.code and (d.code .. ": " .. tostring(d.message or "")) or tostring(d.message or "")) or tostring(d)
                    local sev = type(d) == "table" and d.severity or "error"
                    if sev == "warn" or sev == "warning" then
                        warnings[#warnings + 1] = msg
                    else
                        errors[#errors + 1] = msg
                    end
                end
            end
        end
    end

    return {
        compatible = (#errors == 0),
        errors = errors,
        warnings = warnings,
    }
end

-- Ask active axes whether `manifest` requires relocation before running on `targetHost`.
function M.needs_relocate(scope, manifest, targetHost)
    local reasons = {}
    for _, entry in ipairs(get_axes(scope)) do
        local ax = entry.impl
        if type(ax.needs_relocate) == "function" then
            local needed, reason = ax.needs_relocate(manifest, targetHost)
            if needed then
                reasons[#reasons + 1] = tostring(reason or entry.name)
            end
        end
    end
    return (#reasons > 0), reasons
end

return M
