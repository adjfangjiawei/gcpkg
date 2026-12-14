-- gcpkg.abi -- 100% Pure 3-Way Multi-Axis ABI Algebra Engine (Boundary #63 / §8.11 #1).
--
-- Microkernel purity invariant:
--   ZERO hardcoded OS, architecture, ELF/Mach-O/PE, libc, stdlib, GPU, Ring,
--   driver_binding, rpaths, interps, or surface concepts!
--   Every ABI dimension is contributed dynamically by installed plugins inside
--   the active `scope(P)` via `abi_axes`:
--     {
--       name                = "axis_id",
--       priority            = 100,
--       identity_part       = function(axisFacts, allFacts) -> scalar|table|nil end,  -- pre-build SlotKey input
--       runtime_requirement = function(axisFacts, allFacts) -> table|nil end,         -- persisted runtime contract
--       probe_host          = function(scope, opts) -> factTable end,                 -- observed host fact
--       inspect_artifact    = function(scope, target, opts) -> factTable end,         -- post-build ObservedArtifactABI
--       satisfies_declared  = function(observed, declared, manifest) -> diagList end, -- post-build acceptance gate
--       compare_host        = function(artFacts, hostFacts, manifest, opts) -> diagList end,
--       compare_graph       = function(nodeA, nodeB, opts) -> diagList end,
--       needs_relocate      = function(manifest, targetHost) -> bool, string end,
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
        local probeFn = type(ax.observed_host_fact) == "function" and ax.observed_host_fact or ax.probe_host
        if type(probeFn) == "function" then
            local res = probeFn(scope, opts)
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

-- Inspect an installed prefix / artifact directory using every axis registered in `scope`
-- to produce `ObservedArtifactABI` (post-build audit).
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

-- Compute pre-build `DeclaredABIConstraints` from active axes (zero build-output dependency!)
-- and enforce `RequiredAxes ⊆ VerifiedAxes` (`E_PROFILE_INCOMPLETE`).
function M.declared_constraints(scope, facts, requiredAxes)
    facts = facts or {}
    local identityParts = {}
    local runtimeReqs = {}
    local verifiedAxes = {}

    for _, entry in ipairs(get_axes(scope)) do
        local ax = entry.impl
        local axisFacts = (type(facts.axes) == "table" and facts.axes[entry.name]) or facts
        verifiedAxes[entry.name] = true
        local idFn = type(ax.identity_part) == "function" and ax.identity_part or ax.slot_key_part
        if type(idFn) == "function" then
            local val = idFn(axisFacts, facts)
            if val ~= nil and tostring(val) ~= "" then
                identityParts[entry.name] = val
            end
        end
        if type(ax.runtime_requirement) == "function" then
            local req = ax.runtime_requirement(axisFacts, facts)
            if req ~= nil then
                runtimeReqs[entry.name] = req
            end
        end
    end

    if type(requiredAxes) == "table" then
        local missing = {}
        local missingFacts = {}
        for _, reqAx in ipairs(requiredAxes) do
            local axName = tostring(reqAx)
            if not verifiedAxes[axName] then
                missing[#missing + 1] = axName
            elseif identityParts[axName] == nil then
                missingFacts[#missingFacts + 1] = axName
            end
        end
        if #missing > 0 then
            error("E_PROFILE_INCOMPLETE: required ABI axis plugin(s) not active in scope: "
                  .. table.concat(missing, ", "))
        end
        if #missingFacts > 0 then
            error("E_PROFILE_FACT_REQUIRED: active ABI axis plugin(s) produced no declared fact: "
                  .. table.concat(missingFacts, ", "))
        end
    end

    -- Fallback flat scalar facts when no dynamic ABI axis plugins are active yet.
    if next(identityParts) == nil then
        for _, k in ipairs(util.keys(facts)) do
            if k ~= "axes" and type(facts[k]) ~= "table" and facts[k] ~= nil then
                identityParts[tostring(k)] = facts[k]
            end
        end
    end

    local digest = util.canonical_hash("gcpkg.abi.v1", identityParts)
    return {
        identity_parts = identityParts,
        runtime_requirements = runtimeReqs,
        verified_axes = util.keys(verifiedAxes),
        digest = digest,
        short_digest = digest:sub(1, 16),
    }
end

-- Synthesize a canonical deterministic ABI slot key digest from all active axes in `scope`
-- using §9.4 `canonical_hash_v1("gcpkg.abi.v1", identityParts)`.
function M.slot_key_part(scope, facts, requiredAxes)
    local decl = M.declared_constraints(scope, facts, requiredAxes)
    return decl.digest, decl.short_digest, decl
end

-- Post-build acceptance gate (§8.11 Contract 1 / §8.12 Model 1):
-- Verifies `ObservedArtifactABI satisfies DeclaredABIConstraints`.
function M.verify_observed_satisfies_declared(scope, declared, observed, manifest)
    local errors = {}
    local warnings = {}
    if type(declared) ~= "table" or type(observed) ~= "table" then
        return { ok = true, errors = errors, warnings = warnings }
    end
    local obsAxes = type(observed.axes) == "table" and observed.axes or {}
    local declParts = type(declared.identity_parts) == "table" and declared.identity_parts or {}

    for _, entry in ipairs(get_axes(scope)) do
        local ax = entry.impl
        local obsAx = obsAxes[entry.name]
        local declAx = declParts[entry.name]
        if type(ax.satisfies_declared) == "function" then
            local diags = ax.satisfies_declared(obsAx, declAx, manifest)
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
        elseif declAx ~= nil and type(obsAx) == "table" and obsAx.identity_part ~= nil then
            if tostring(obsAx.identity_part) ~= tostring(declAx) then
                errors[#errors + 1] = "E_ABI_INCOMPATIBLE: axis '" .. entry.name
                                      .. "' observed '" .. tostring(obsAx.identity_part)
                                      .. "' does not satisfy declared '" .. tostring(declAx) .. "'"
            end
        end
    end

    return {
        ok = (#errors == 0),
        errors = errors,
        warnings = warnings,
    }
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
