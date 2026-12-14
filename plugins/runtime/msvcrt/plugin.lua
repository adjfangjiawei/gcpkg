-- Windows Legacy MSVCRT Runtime ABI Axis Plugin (Boundaries #64, #65, #66, #76).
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
                return { libc = "msvcrt" }
            end,
            inspect_artifact = function(_, prefix)
                local bins = pe.scan_prefix(prefix)
                local hasMsvcrt, hasUcrt = false, false
                for _, b in ipairs(bins) do
                    for _, dll in ipairs(b.needed or {}) do
                        local low = dll:lower()
                        if low == "msvcrt.dll" then hasMsvcrt = true
                        elseif low:match("^ucrtbase") or low:match("^api%-ms%-win%-crt%-") then hasUcrt = true end
                    end
                end
                local found = hasMsvcrt and "msvcrt" or (hasUcrt and "ucrt" or nil)
                return { libc = found, mixed_crt = (hasMsvcrt and hasUcrt) or nil }
            end,
            slot_key_part = function() return "msvcrt" end,
            compare_host = function(art, host)
                local diags = {}
                if art.mixed_crt then
                    diags[#diags + 1] = {
                        code = "E_CRT_MIX",
                        message = "PE artifact mixes both msvcrt.dll and ucrt imports",
                    }
                end
                if art.libc and host.libc and art.libc ~= host.libc then
                    diags[#diags + 1] = {
                        code = "E_CRT_MIX",
                        message = "PE artifact imports " .. tostring(art.libc) .. " (incompatible with msvcrt target)",
                    }
                end
                return diags
            end,
            compare_graph = function(nodes)
                local seen, diags = nil, {}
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
            services = { libc = { msvcrt = { name = "msvcrt", impl = api, priority = 20 } } },
        }
    end,
}
