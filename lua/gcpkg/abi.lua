-- gcpkg.abi -- Pure microkernel axis-driven ABI & compatibility engine.
--
-- Microkernel Iron Law:
--   This module contains ZERO concrete ABI dimensions (NO OS/arch rules,
--   NO C/C++ runtime or stdlib knowledge, NO ISA tables, NO SONAME tables,
--   NO GPU/NUMA/driver rules, NO static YAML rule files).
--   Every concrete ABI dimension is registered dynamically by real tool /
--   platform / runtime / hardware plugin ports via `abi.register_axis(name, spec)`.
--   Adding a brand-new ABI probe or compatibility dimension requires ZERO edits
--   to the microkernel.
local util = require("gcpkg.util")
local bus = require("gcpkg.bus")

local M = {
    _axes = {},
    _axisOrder = nil,
    _hostCache = nil,
    _fullProbed = false,
}

M.RING = {
    PURE = 0,
    BASE_RUNTIME = 1,
    SYSTEM_EXT = 2,
    KERNEL_DRIVER = 3,
}

-- --------------------------------------------------- Generic Version Math ---

local function parse_version(v)
    if type(v) ~= "string" then return nil end
    local nums = {}
    for tok in v:gmatch("%d+") do
        nums[#nums + 1] = tonumber(tok)
    end
    if #nums == 0 then return nil end
    return nums
end

function M.cmp_version(a, b)
    local va, vb = parse_version(tostring(a or "")), parse_version(tostring(b or ""))
    if not va and not vb then return 0 end
    if not va then return -1 end
    if not vb then return 1 end
    local n = math.max(#va, #vb)
    for i = 1, n do
        local x, y = va[i] or 0, vb[i] or 0
        if x ~= y then return x < y and -1 or 1 end
    end
    return 0
end

function M.max_version(a, b)
    if not a or a == "" then return b end
    if not b or b == "" then return a end
    return M.cmp_version(a, b) >= 0 and a or b
end

-- ---------------------------------------------------------- Axis Registry ---

function M.register_axis(name, spec)
    assert(type(name) == "string" and name ~= "", "abi.register_axis: name required")
    assert(type(spec) == "table", "abi.register_axis: spec table required")
    spec.name = name
    spec.priority = tonumber(spec.priority) or 50
    M._axes[name] = spec
    M._axisOrder = nil
    M._hostCache = nil
    M._fullProbed = false
    return spec
end

function M.unregister_axis(name)
    M._axes[name] = nil
    M._axisOrder = nil
    M._hostCache = nil
    M._fullProbed = false
end

function M.axis(name)
    bus.ensure_activated()
    return M._axes[name]
end

function M.axes()
    bus.ensure_activated()
    if M._axisOrder then return M._axisOrder end
    local list = {}
    for _, spec in pairs(M._axes) do list[#list + 1] = spec end
    table.sort(list, function(a, b)
        if a.priority ~= b.priority then return a.priority < b.priority end
        return tostring(a.name) < tostring(b.name)
    end)
    M._axisOrder = list
    return list
end

function M.reset_cache()
    M._hostCache = nil
    M._fullProbed = false
end

-- ------------------------------------------------------- Host Probing Bus ---

function M.probe_host(opts)
    opts = opts or {}
    local axes = M.axes()
    local fastOnly = opts.fast == true or opts.skip_slow == true or opts.skip_gpu == true

    if M._hostCache and not opts.refresh and not opts.force then
        if not fastOnly and not M._fullProbed then
            for _, ax in ipairs(axes) do
                if ax.slow == true and type(ax.probe) == "function" then
                    pcall(ax.probe, M._hostCache, opts)
                end
            end
            M._fullProbed = true
        end
        return M._hostCache
    end

    local facts = { schema = 1, axes = {} }
    for _, ax in ipairs(axes) do
        if not ax.slow and type(ax.probe) == "function" then
            pcall(ax.probe, facts, opts)
        end
    end
    M._fullProbed = false
    if not fastOnly then
        for _, ax in ipairs(axes) do
            if ax.slow == true and type(ax.probe) == "function" then
                pcall(ax.probe, facts, opts)
            end
        end
        M._fullProbed = true
    end
    M._hostCache = facts
    return facts
end

function M.compact_host(facts)
    facts = facts or M.probe_host({ fast = true })
    local out = { schema = 1 }
    for _, ax in ipairs(M.axes()) do
        if type(ax.compact) == "function" then
            pcall(ax.compact, facts, out)
        elseif facts[ax.name] ~= nil then
            out[ax.name] = util.deepcopy(facts[ax.name])
        end
    end
    return out
end

function M.format_host(facts)
    facts = facts or M.probe_host()
    local lines = {}
    for _, ax in ipairs(M.axes()) do
        if type(ax.format_host) == "function" then
            local ok, s = pcall(ax.format_host, facts)
            if ok and type(s) == "string" and s ~= "" then
                lines[#lines + 1] = s
            end
        end
    end
    return table.concat(lines, "\n")
end

-- ------------------------------------------- Profile Normalize & Slot Tag ---

function M.normalize_surface(s)
    local v = tostring(s or ""):lower()
    return v ~= "" and v or "default"
end

function M.normalize(raw, hostFacts)
    raw = type(raw) == "table" and raw or {}
    hostFacts = hostFacts or M.probe_host({ fast = true })
    local profile = { schema = 1 }
    for k, v in pairs(raw) do
        profile[k] = util.deepcopy(v)
    end
    for _, ax in ipairs(M.axes()) do
        if type(ax.normalize) == "function" then
            pcall(ax.normalize, raw, hostFacts, profile)
        end
    end
    return profile
end

function M.slot_tag(profile, surface, ctx)
    profile = profile or {}
    surface = M.normalize_surface(surface)
    local parts = {}
    for _, ax in ipairs(M.axes()) do
        if type(ax.slot_tag) == "function" then
            local ok, tok = pcall(ax.slot_tag, profile, surface, ctx)
            if ok and type(tok) == "string" and tok ~= "" then
                parts[#parts + 1] = tok
            end
        end
    end
    if #parts == 0 then return nil end
    return table.concat(parts, "-")
end

function M.format_profile(profile)
    profile = profile or {}
    local parts = {}
    for _, ax in ipairs(M.axes()) do
        if type(ax.format_profile) == "function" then
            local ok, s = pcall(ax.format_profile, profile)
            if ok and type(s) == "string" and s ~= "" then
                parts[#parts + 1] = s
            end
        elseif profile[ax.name] ~= nil and type(profile[ax.name]) ~= "table" then
            parts[#parts + 1] = ax.name .. "=" .. tostring(profile[ax.name])
        end
    end
    return table.concat(parts, ", ")
end

-- ---------------------------------------------------- Artifact Inspection ---

function M.inspect_artifact(targetPath, opts)
    opts = opts or {}
    local audit = {
        binary_count = 0,
        highest_ring = 0,
        rpaths = {},
        interps = {},
        axes = {},
    }
    for _, ax in ipairs(M.axes()) do
        if type(ax.inspect_artifact) == "function" then
            pcall(ax.inspect_artifact, targetPath, audit, opts)
        end
    end
    return audit
end

-- ----------------------------------------- Generic Compatibility Checking ---

function M.compare(manifest, targetHost, opts)
    opts = opts or {}
    manifest = manifest or {}
    targetHost = targetHost or {}

    local reasons, warnings = {}, {}
    local scope = manifest.scope or "store"
    local oldRel = manifest.relocation or {}
    local audit = manifest.binary_audit or manifest.elf_audit or {}
    local surface = M.normalize_surface(manifest.abi_surface)
    local ring = tonumber(manifest.compat_ring) or tonumber(audit.highest_ring) or 0
    local driverBinding = manifest.driver_binding or "hard"

    local function fail(code, detail)
        reasons[#reasons + 1] = { code = code, detail = detail, message = detail }
    end
    local function warn(code, detail)
        warnings[#warnings + 1] = { code = code, detail = detail, message = detail }
    end

    if scope == "system" or oldRel.strategy == "reinstall" then
        fail("E_SYSTEM_SCOPE", "port has system scope / host-bound effects")
    end

    local isBinary = (tonumber(audit.binary_count) or tonumber(audit.elf_count) or tonumber(oldRel.binary_count) or tonumber(oldRel.elf_count) or 0) > 0
        or (type(manifest.libs) == "table" and #manifest.libs > 0)
        or (type(manifest.binaries) == "table" and #manifest.binaries > 0)

    if surface ~= "header" and isBinary and next(targetHost) ~= nil then
        local helpers = {
            abi = M,
            surface = surface,
            ring = ring,
            driver_binding = driverBinding,
            fail = fail,
            warn = warn,
        }
        local ring3Handled = false
        for _, ax in ipairs(M.axes()) do
            if type(ax.compare_host) == "function" then
                local ok, handled = pcall(ax.compare_host, manifest, targetHost, opts, helpers)
                if ok and handled == true then ring3Handled = true end
            end
        end
        if ring >= M.RING.KERNEL_DRIVER and driverBinding ~= "dlopen-stub" and not ring3Handled then
            if not opts.allow_ring3_relocate then
                fail("E_DRIVER_ABI_MISMATCH",
                     "Ring-3 driver-coupled artifact requires target-side verification or rebuild")
            end
        end
    end

    if #reasons > 0 then
        return {
            decision = (scope == "system" or oldRel.strategy == "reinstall") and "reinstall" or "rebuild",
            compatible = false,
            ring = ring,
            reasons = reasons,
            diagnostics = reasons,
            warnings = warnings,
            needs_binary_relocate = false,
            needs_prefix_rewrite = false,
        }
    end

    local oldStore = opts.old_store or ""
    local newStore = opts.new_store or oldStore
    local storeMoved = (oldStore ~= "" and newStore ~= "" and oldStore ~= newStore)

    local needsBinaryReloc = false
    if audit.has_old_store_rpath and storeMoved then
        needsBinaryReloc = true
    elseif storeMoved and type(audit.rpaths) == "table" then
        for _, rp in ipairs(audit.rpaths) do
            if tostring(rp):find(oldStore, 1, true) then
                needsBinaryReloc = true
                break
            end
        end
    end
    if not needsBinaryReloc and targetHost.interp and type(audit.interps) == "table" then
        for _, interp in ipairs(audit.interps) do
            if interp ~= "" and interp ~= targetHost.interp then
                needsBinaryReloc = true
                break
            end
        end
    end
    if next(audit) == nil and oldRel.needs_binary_relocate and storeMoved then
        needsBinaryReloc = true
    end

    local needsPrefixRewrite = (oldRel.needs_prefix_rewrite == true) and storeMoved
    local decision = "reuse-direct"
    if needsBinaryReloc then
        decision = "binary-relocate"
    elseif needsPrefixRewrite then
        decision = "rewrite-prefix"
    end

    return {
        decision = decision,
        compatible = true,
        ring = ring,
        reasons = reasons,
        diagnostics = reasons,
        warnings = warnings,
        needs_binary_relocate = needsBinaryReloc,
        needs_prefix_rewrite = needsPrefixRewrite,
    }
end

M.compare_host = M.compare

function M.check_graph(nodes, targetProfile, opts)
    opts = opts or {}
    local errors, warnings = {}, {}
    local helpers = {
        abi = M,
        error = function(diag) errors[#errors + 1] = diag end,
        warn = function(diag) warnings[#warnings + 1] = diag end,
    }
    for _, ax in ipairs(M.axes()) do
        if type(ax.compare_graph) == "function" then
            pcall(ax.compare_graph, nodes, targetProfile, opts, helpers)
        end
    end
    return { ok = (#errors == 0), errors = errors, warnings = warnings }
end

function M.verify_artifact(manifest, expectedProfile, opts)
    opts = opts or {}
    local errors, warnings = {}, {}
    local helpers = {
        abi = M,
        error = function(diag) errors[#errors + 1] = diag end,
        warn = function(diag) warnings[#warnings + 1] = diag end,
    }
    for _, ax in ipairs(M.axes()) do
        if type(ax.compare_artifact) == "function" then
            pcall(ax.compare_artifact, manifest, expectedProfile, opts, helpers)
        end
    end
    return { ok = (#errors == 0), errors = errors, warnings = warnings }
end

return M
