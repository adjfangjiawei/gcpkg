-- FreeBSD libc Runtime ABI Axis Plugin (Boundaries #64, #65, #66, #76).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")
local version = require("gcpkg.version")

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
                local maxFbsd = opts.fbsd_sym_version
                if not maxFbsd and fs.isfile("/lib/libc.so.7") then
                    local raw = fs.read("/lib/libc.so.7") or ""
                    for v in raw:gmatch("FBSD_(%d+%.%d+)") do
                        if not maxFbsd or version.compare(v, maxFbsd) > 0 then maxFbsd = v end
                    end
                end
                return {
                    libc = "freebsd-libc",
                    fbsd_sym_version = maxFbsd,
                    interp = facts.default_interp or "/libexec/ld-elf.so.1",
                }
            end,
            inspect_artifact = function(_, prefix)
                local bins = elf.scan_prefix(prefix)
                local maxReq, detected = nil, nil
                for _, b in ipairs(bins) do
                    if b.interp == "/libexec/ld-elf.so.1" then detected = "freebsd-libc" end
                    for _, n in ipairs(b.needed or {}) do
                        if n == "libc.so.7" then detected = "freebsd-libc" end
                    end
                    for _, vn in ipairs(b.verneed or {}) do
                        local v = tostring(vn.version or ""):match("^FBSD_(%d+%.%d+)$")
                        if v then
                            detected = "freebsd-libc"
                            if not maxReq or version.compare(v, maxReq) > 0 then maxReq = v end
                        end
                    end
                end
                return { libc = detected, max_fbsd = maxReq }
            end,
            slot_key_part = function() return "freebsd-libc" end,
            compare_host = function(art, host)
                local diags = {}
                if art.libc and host.libc and art.libc ~= host.libc then
                    diags[#diags + 1] = { code = "E_LIBC_MISMATCH", message = "artifact libc=" .. tostring(art.libc) .. " != freebsd-libc" }
                end
                if art.max_fbsd and host.fbsd_sym_version and version.compare(art.max_fbsd, host.fbsd_sym_version) > 0 then
                    diags[#diags + 1] = {
                        code = "E_FBSD_SYMBOL_TOO_NEW",
                        message = "artifact requires FBSD_" .. art.max_fbsd .. " > host FBSD_" .. host.fbsd_sym_version,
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
                                message = "cannot mix libc '" .. seen .. "' and '" .. lc .. "' in a FreeBSD link closure",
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
            services = { libc = { ["freebsd-libc"] = { name = "freebsd-libc", impl = api, priority = 10 } } },
        }
    end,
}
