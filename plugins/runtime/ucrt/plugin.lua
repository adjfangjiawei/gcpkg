-- Windows Universal C Runtime (UCRT) ABI Axis Plugin (Boundaries #64, #65, #66, #76).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local pe = scope:use("plugins/binfmt/pe")
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}

        local axis = {
            name = "libc",
            priority = 30,
            probe_host = function()
                return { libc = "ucrt" }
            end,
            inspect_artifact = function(_, prefix)
                local bins = pe.scan_prefix(prefix)
                local found = nil
                for _, b in ipairs(bins) do
                    for _, dll in ipairs(b.needed or {}) do
                        local low = dll:lower()
                        if low == "msvcrt.dll" then
                            found = "msvcrt"
                        else
                            for _, pat in ipairs(facts.dll_patterns or {}) do
                                if low:match(pat) then found = "ucrt"; break end
                            end
                        end
                    end
                end
                return { libc = found }
            end,
            slot_key_part = function() return "ucrt" end,
            compare_host = function(art, host)
                local diags = {}
                if art.libc and host.libc and art.libc ~= host.libc then
                    diags[#diags + 1] = {
                        code = "E_CRT_MIX",
                        message = "PE artifact imports " .. tostring(art.libc) .. " != target Windows CRT " .. tostring(host.libc),
                    }
                end
                return diags
            end,
            compare_graph = function(nodes)
                local seen = nil
                local diags = {}
                for _, n in ipairs(nodes or {}) do
                    local crt = n.abi and n.abi.axes and n.abi.axes.libc and n.abi.axes.libc.libc
                    if crt then
                        if seen and seen ~= crt then
                            diags[#diags + 1] = {
                                code = "E_CRT_MIX",
                                message = "cannot mix Windows CRTs '" .. seen .. "' and '" .. crt .. "' in one link closure",
                            }
                        end
                        seen = crt
                    end
                end
                return diags
            end,
        }

        local api = { facts = facts }
        return {
            api = api,
            abi_axes = { axis },
            services = { libc = { ucrt = { name = "ucrt", impl = api, priority = 10 } } },
        }
    end,
}
