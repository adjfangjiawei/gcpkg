-- gcpkg.host_facts -- Backwards-compatible facade over the pure axis-driven `gcpkg.abi`.
local abi = require("gcpkg.abi")
local bus = require("gcpkg.bus")

local M = { _extra_probed = false }

function M.register_probe(name, fn)
    abi.register_axis("custom_probe_" .. tostring(name), {
        priority = 90,
        probe = function(facts) fn(facts, name) end,
    })
end

function M.port_probes(roots)
    if roots then bus.activate_roots(roots) end
    local out = {}
    for _, ax in ipairs(abi.axes()) do
        if type(ax._plugin_mod) == "table" then
            out[#out + 1] = ax._plugin_mod
        end
    end
    return out
end

function M.reset()
    abi.reset_cache()
    M._extra_probed = false
end

function M.collect(opts)
    opts = opts or {}
    if opts.roots then bus.activate_roots(opts.roots) end
    local facts = abi.probe_host({
        fast = opts.skip_gpu == true or opts.fast == true,
        refresh = opts.refresh == true,
        roots = opts.roots,
    })
    M._extra_probed = abi._fullProbed == true
    return facts
end

function M.compact(facts)
    return abi.compact_host(facts)
end

function M.format_summary(facts)
    local s = abi.format_host(facts)
    if s ~= "" then return s end
    facts = facts or M.collect({ fast = true })
    return "os/arch      : " .. tostring(facts.os) .. "/" .. tostring(facts.arch)
end

return M
