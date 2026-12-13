-- Android Bionic libc Runtime ABI Axis Plugin (Boundaries #64, #66, #68, #76).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local elf = scope:use("plugins/binfmt/elf")
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}

        local axis = {
            name = "libc",
            priority = 30,
            probe_host = function(_, opts)
                opts = opts or {}
                local interp = fs.isfile("/system/bin/linker64") and "/system/bin/linker64" or "/system/bin/linker"
                return { libc = "bionic", interp = interp, api_level = tonumber(opts.api_level) }
            end,
            inspect_artifact = function(_, prefix)
                local bins = elf.scan_prefix(prefix)
                local detected = nil
                local hasAndroidRel = false
                for _, b in ipairs(bins) do
                    if b.android_rel then hasAndroidRel = true; detected = "bionic" end
                    if b.interp then
                        if b.interp:find("/system/bin/linker", 1, true) then detected = "bionic"
                        elseif b.interp:find("ld%-linux") then detected = "glibc"
                        elseif b.interp:find("ld%-musl") then detected = "musl" end
                    end
                    for _, n in ipairs(b.needed or {}) do
                        if n == "libc.so" then detected = detected or "bionic"
                        elseif n == "libc.so.6" then detected = "glibc" end
                    end
                end
                return { libc = detected, android_rel = hasAndroidRel }
            end,
            slot_key_part = function() return "bionic" end,
            compare_host = function(art, host)
                local diags = {}
                if art.libc and host.libc and art.libc ~= host.libc then
                    diags[#diags + 1] = {
                        code = "E_LIBC_MISMATCH",
                        message = "artifact links " .. tostring(art.libc) .. " (Android requires bionic libc.so)",
                    }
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
                                message = "cannot mix libc '" .. seen .. "' and '" .. lc .. "' in an Android link closure",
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
            services = { libc = { bionic = { name = "bionic", impl = api, priority = 10 } } },
        }
    end,
}
