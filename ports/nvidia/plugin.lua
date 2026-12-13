-- NVIDIA / CUDA GPU ABI axis plugin (`ports/nvidia/plugin.lua`).
-- Dynamically registers the `cuda` hardware/driver ABI axis onto `gcpkg.abi`
-- without modifying a single line of the microkernel.
local M = {}

function M.activate(bus, dir, portId)
    local abi = require("gcpkg.abi")
    local probe = gcpkg.sys.loadchunk(dir .. "/probe.lua")
    local function capture_quiet(argv, allowNonZero)
        local exec = require("gcpkg.exec")
        local ok, out, code = pcall(exec.capture, argv, { toolchain = false })
        if ok and type(out) == "string" and (allowNonZero or code == 0) then return out end
        return nil
    end
    abi.register_axis("cuda", {
        priority = 60,
        slow = true,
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
            if raw.gpu_arch and tostring(raw.gpu_arch) ~= "" then
                profile.gpu_arch = tostring(raw.gpu_arch)
            end
        end,
        slot_tag = function(profile, surface)
            if surface == "header" or surface == "tool" then return nil end
            return (profile.gpu_arch and profile.gpu_arch ~= "") and tostring(profile.gpu_arch) or nil
        end,
        compare_host = function(manifest, targetHost, opts, helpers)
            return probe.abi_compare(manifest, targetHost, opts, helpers)
        end,
    })
end

return M
