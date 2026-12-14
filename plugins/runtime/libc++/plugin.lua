-- LLVM libc++ C++ Runtime ABI Axis Plugin (Boundaries #64, #66, #76).
-- Works orthogonally across ELF (Linux/FreeBSD/Android) and Mach-O (macOS).
-- Supports coexistence on Linux hosts whose system default is `libstdc++` whenever
-- `libc++.so.1` is present on host or bundled in Store, while still blocking single-closure mixing!
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local osApi = scope:select_service("os")
        local binfmt = scope:select_service("binfmt")
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}

        local function has_host_libcxx()
            -- macOS 11+ (Big Sur+) keeps /usr/lib/libc++.1.dylib inside the dyld shared cache (no file on disk).
            if osApi and osApi.facts and osApi.facts.os == "macos" then
                return true
            end
            for _, p in ipairs(facts.search_paths or {}) do
                if fs.isfile(p) then return true end
            end
            return false
        end

        local axis = {
            name = "stdlib",
            priority = 40,
            probe_host = function()
                return {
                    stdlib = "libc++",
                    has_libcxx = has_host_libcxx(),
                }
            end,
            inspect_artifact = function(_, prefix)
                local hasLibcxx, hasLibstdcxx = false, false
                if binfmt and binfmt.scan_prefix then
                    for _, b in ipairs(binfmt.scan_prefix(prefix) or {}) do
                        for _, n in ipairs(b.needed or {}) do
                            if n:find("libc++", 1, true) then hasLibcxx = true
                            elseif n:find("libstdc++", 1, true) then hasLibstdcxx = true end
                        end
                    end
                end
                for _, rel in ipairs(fs.walk_files(prefix) or {}) do
                    if rel:match("%.a$") then
                        local raw = fs.read(util.join(prefix, rel)) or ""
                        if raw:find("_ZNSt3__1", 1, true) or raw:find("_ZNSt3__u", 1, true) then
                            hasLibcxx = true
                        end
                        if raw:find("_ZNSt7__cxx11", 1, true) or raw:find("_ZNSs", 1, true) then
                            hasLibstdcxx = true
                        end
                    end
                end
                local detected = hasLibcxx and "libc++" or (hasLibstdcxx and "libstdc++" or nil)
                return {
                    stdlib = detected,
                    mixed_stdlib = (hasLibcxx and hasLibstdcxx) or nil,
                }
            end,
            slot_key_part = function() return "libcxx" end,
            compare_host = function(art, host)
                local diags = {}
                if art.mixed_stdlib then
                    diags[#diags + 1] = {
                        code = "E_GRAPH_STDLIB_MIX",
                        message = "artifact mixes both libc++ and libstdc++ symbols/libraries",
                    }
                end
                if art.stdlib == "libc++" then
                    if host.has_libcxx == false and host.stdlib ~= "libc++" then
                        diags[#diags + 1] = {
                            code = "E_CXX_STDLIB_MISMATCH",
                            message = "artifact requires libc++ but target host has no libc++ runtime installed",
                        }
                    end
                elseif art.stdlib and host.stdlib and art.stdlib ~= host.stdlib then
                    diags[#diags + 1] = {
                        code = "E_CXX_STDLIB_MISMATCH",
                        message = "artifact uses " .. tostring(art.stdlib) .. " != libc++",
                    }
                end
                return diags
            end,
            compare_graph = function(nodes)
                local seen = nil
                local diags = {}
                for _, n in ipairs(nodes or {}) do
                    local st = n.abi and n.abi.axes and n.abi.axes.stdlib and n.abi.axes.stdlib.stdlib
                    if st then
                        if seen and seen ~= st then
                            diags[#diags + 1] = {
                                code = "E_GRAPH_STDLIB_MIX",
                                message = "cannot mix C++ stdlibs '" .. seen .. "' and '" .. st .. "' in one link closure",
                            }
                        end
                        seen = st
                    end
                end
                return diags
            end,
        }

        local api = {
            facts = facts,
            cxx_flags = function() return { "-stdlib=libc++" } end,
        }
        return {
            api = api,
            abi_axes = { axis },
            services = { stdlib = { ["libc++"] = { name = "libc++", impl = api, priority = 20 } } },
        }
    end,
}
