-- Windows MSVC STL C++ Runtime ABI Axis Plugin (Boundaries #64, #65, #66, #76).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local pe = scope:use("plugins/binfmt/pe")
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}

        local axis = {
            name = "stdlib",
            priority = 40,
            probe_host = function(_, opts)
                opts = opts or {}
                return { stdlib = "msvc-stl", crt_linkage = opts.crt_linkage or "MD" }
            end,
            inspect_artifact = function(_, prefix)
                local bins = pe.scan_prefix(prefix)
                local usesMsvcCxx = false
                local hasMD, hasMT = false, false
                for _, b in ipairs(bins) do
                    for _, dll in ipairs(b.needed or {}) do
                        local low = dll:lower()
                        for _, pat in ipairs(facts.dll_patterns or {}) do
                            if low:match(pat) then
                                usesMsvcCxx = true
                                hasMD = true
                                break
                            end
                        end
                    end
                end
                for _, rel in ipairs(fs.walk_files(prefix) or {}) do
                    if rel:match("%.lib$") then
                        local raw = fs.read(util.join(prefix, rel)) or ""
                        local low = raw:lower()
                        if low:find("msvcprt", 1, true) then
                            usesMsvcCxx = true
                            hasMD = true
                        end
                        if low:find("libcpmt", 1, true) then
                            usesMsvcCxx = true
                            hasMT = true
                        end
                    end
                end
                local crtLinkage = hasMD and "MD" or (hasMT and "MT" or nil)
                return {
                    stdlib = usesMsvcCxx and "msvc-stl" or nil,
                    crt_linkage = crtLinkage,
                    mixed_crt_linkage = (hasMD and hasMT) or nil,
                }
            end,
            slot_key_part = function(f)
                return "msvc-" .. tostring((f and f.crt_linkage) or "MD")
            end,
            compare_host = function(art, host)
                local diags = {}
                if art.mixed_crt_linkage then
                    diags[#diags + 1] = {
                        code = "E_MSVC_CRT_MIX",
                        message = "artifact mixes MSVC /MD and /MT runtime linkage",
                    }
                end
                if art.stdlib and host.stdlib and art.stdlib ~= host.stdlib then
                    diags[#diags + 1] = { code = "E_CXX_STDLIB_MISMATCH", message = "artifact stdlib=" .. tostring(art.stdlib) .. " != msvc-stl" }
                end
                return diags
            end,
            compare_graph = function(nodes)
                local seenLink = nil
                local diags = {}
                for _, n in ipairs(nodes or {}) do
                    local lk = n.abi and n.abi.axes and n.abi.axes.stdlib and n.abi.axes.stdlib.crt_linkage
                    if lk then
                        if seenLink and seenLink ~= lk then
                            diags[#diags + 1] = {
                                code = "E_MSVC_CRT_MIX",
                                message = "cannot mix MSVC /MD and /MT runtime linkage in one link closure",
                            }
                        end
                        seenLink = lk
                    end
                end
                return diags
            end,
        }

        local api = {
            facts = facts,
            cxx_flags = function(opts)
                return { (opts and opts.crt_linkage == "MT") and "/MT" or "/MD" }
            end,
        }
        return {
            api = api,
            abi_axes = { axis },
            services = { stdlib = { ["msvc-stl"] = { name = "msvc-stl", impl = api, priority = 10 } } },
        }
    end,
}
