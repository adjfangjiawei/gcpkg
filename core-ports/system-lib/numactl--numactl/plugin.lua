-- NUMA hardware ABI axis plugin (`core-ports/system-lib/numactl--numactl/plugin.lua`).
-- Pure behavior over sibling `probe.yaml`.
local M = {}

function M.activate(bus, dir, portId)
    local abi = require("gcpkg.abi")
    local yaml = require("gcpkg.yaml")
    local util = require("gcpkg.util")
    local cfg = yaml.parse_file(dir .. "/probe.yaml") or {}
    local axCfg = type(cfg.abi_axis) == "table" and cfg.abi_axis or {}
    local skipSurfaces = {}
    for _, s in ipairs(axCfg.skip_surfaces or { "header", "tool" }) do skipSurfaces[s] = true end

    local prevDir = _G.GCPKG_PORT_DIR
    _G.GCPKG_PORT_DIR = dir
    local probe = gcpkg.sys.loadchunk(dir .. "/probe.lua")
    _G.GCPKG_PORT_DIR = prevDir

    local function capture_quiet(argv, allowNonZero)
        local exec = require("gcpkg.exec")
        local ok, out, code = pcall(exec.capture, argv, { toolchain = false })
        if ok and type(out) == "string" and (allowNonZero or code == 0) then return out end
        return nil
    end

    abi.register_axis(tostring(axCfg.name or "numa"), {
        priority = tonumber(axCfg.priority) or 40,
        _plugin_mod = probe,
        probe = function(facts, opts)
            probe.probe(facts, { capture_quiet = capture_quiet, roots = opts and opts.roots })
        end,
        compact = function(facts, out)
            if type(probe.compact) == "function" then probe.compact(facts, out) end
        end,
        format_host = function(facts)
            if type(probe.format_summary) == "function" then return probe.format_summary(facts) end
            return nil
        end,
        normalize = function(raw, _, profile)
            if raw.numa ~= nil then profile.numa = raw.numa == true or tostring(raw.numa) == "true" end
        end,
        slot_tag = function(profile, surface)
            if skipSurfaces[surface] then return nil end
            return profile.numa == true and "numa" or nil
        end,
        compare_host = function(manifest, targetHost, opts, helpers)
            if type(probe.abi_compare) == "function" then
                return probe.abi_compare(manifest, targetHost, opts, helpers)
            end
            return false
        end,
    })
end

return M
