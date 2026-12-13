-- macOS Darwin libSystem Runtime ABI Axis Plugin (Boundaries #64, #65, #66, #76).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local macho = scope:use("plugins/binfmt/macho")
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}

        local axis = {
            name = "libc",
            priority = 30,
            probe_host = function()
                return { libc = "darwin-libsystem", interp = "/usr/lib/dyld" }
            end,
            inspect_artifact = function(_, prefix)
                local bins = macho.scan_prefix(prefix)
                local linksLibSystem = false
                for _, b in ipairs(bins) do
                    for _, dep in ipairs(b.needed or {}) do
                        if dep == "/usr/lib/libSystem.B.dylib" then linksLibSystem = true end
                    end
                end
                return { libc = linksLibSystem and "darwin-libsystem" or nil }
            end,
            slot_key_part = function() return "darwin-libsystem" end,
            compare_host = function(art, host)
                local diags = {}
                if art.libc and host.libc and art.libc ~= host.libc then
                    diags[#diags + 1] = { code = "E_LIBC_MISMATCH", message = "artifact libc=" .. tostring(art.libc) .. " != darwin-libsystem" }
                end
                return diags
            end,
            compare_graph = function(nodes)
                local seen, diags = nil, {}
                for _, n in ipairs(nodes or {}) do
                    local lc = n.abi and n.abi.axes and n.abi.axes.libc and n.abi.axes.libc.libc
                    if lc then
                        if seen and seen ~= lc then
                            diags[#diags + 1] = {
                                code = "E_LIBC_MISMATCH",
                                message = "cannot mix libc '" .. seen .. "' and '" .. lc .. "' in a macOS link closure",
                            }
                        end
                        seen = lc
                    end
                end
                return diags
            end,
        }

        local api = { facts = facts }
        return {
            api = api,
            abi_axes = { axis },
            services = { libc = { ["darwin-libsystem"] = { name = "darwin-libsystem", impl = api, priority = 10 } } },
        }
    end,
}
