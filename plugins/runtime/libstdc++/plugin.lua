-- GNU libstdc++ C++ Runtime ABI Axis Plugin (Boundaries #64, #66, #76, #78).
-- Pure Lua inspection (ZERO bare `strings`/`nm`/`readelf`!):
--   - Probes host `libstdc++.so.6` max `GLIBCXX_` & `CXXABI_` version tags;
--   - Audits ELF `.gnu.version_r` (`verneed`) and `.a` static archives for
--     `_ZNSt7__cxx11` (cxx11_abi=1) vs `_ZNSs` (cxx11_abi=0) & `libc++` `_ZNSt3__1`;
--   - Enforces `E_GLIBCXX_TOO_NEW`, `E_CXX11_ABI_MISMATCH`, and `E_GRAPH_STDLIB_MIX`.
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")
local version = require("gcpkg.version")

local function scan_max_tag(data, prefix)
    if type(data) ~= "string" then return nil end
    local pat = prefix:gsub("([^%w])", "%%%1") .. "(%d+%.%d+[%.%d]*)"
    local best = nil
    for ver in data:gmatch(pat) do
        if not best or version.compare(ver, best) > 0 then best = ver end
    end
    return best
end

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local elf = scope:use("plugins/binfmt/elf")
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}

        local function probe_host_libstdcxx(opts)
            opts = opts or {}
            local foundPath = nil
            local paths = facts.search_paths or {}
            if opts.arch then
                for _, cand in ipairs(paths) do
                    if cand:find(opts.arch, 1, true) and fs.isfile(cand) then
                        foundPath = cand; break
                    end
                end
            end
            if not foundPath then
                for _, cand in ipairs(paths) do
                    if fs.isfile(cand) then foundPath = cand; break end
                end
            end
            local maxGlibcxx = opts.max_glibcxx
            local maxCxxabi = opts.max_cxxabi
            if foundPath and (not maxGlibcxx or not maxCxxabi) then
                local raw = fs.read(foundPath)
                maxGlibcxx = maxGlibcxx or scan_max_tag(raw, "GLIBCXX_")
                maxCxxabi = maxCxxabi or scan_max_tag(raw, "CXXABI_")
            end
            return {
                stdlib = "libstdc++",
                has_libstdcxx = (foundPath ~= nil),
                max_glibcxx = maxGlibcxx,
                max_cxxabi = maxCxxabi,
                cxx11_abi = tonumber(opts.cxx11_abi or 1),
            }
        end

        local function inspect_artifact(_, prefix)
            local bins = elf.scan_prefix(prefix)
            local hasLibstdcxx, hasLibcxx = false, false
            local maxGlibcxx, maxCxxabi = nil, nil
            local hasCxx11, hasCxx03 = false, false

            for _, b in ipairs(bins) do
                for _, n in ipairs(b.needed or {}) do
                    if n:match("^libstdc%+%+%.so") then hasLibstdcxx = true
                    elseif n:match("^libc%+%+%.so") then hasLibcxx = true end
                end
                for _, vn in ipairs(b.verneed or {}) do
                    local tag = tostring(vn.version or "")
                    local gv = tag:match("^GLIBCXX_(%d+%.%d+[%.%d]*)$")
                    if gv then
                        hasLibstdcxx = true
                        if not maxGlibcxx or version.compare(gv, maxGlibcxx) > 0 then maxGlibcxx = gv end
                    end
                    local cv = tag:match("^CXXABI_(%d+%.%d+[%.%d]*)$")
                    if cv then
                        if not maxCxxabi or version.compare(cv, maxCxxabi) > 0 then maxCxxabi = cv end
                    end
                end
            end

            -- Audit static `.a` archives for C++ stdlib & dual-ABI (`_ZNSt7__cxx11` vs `_ZNSs`)
            for _, rel in ipairs(fs.walk_files(prefix) or {}) do
                if rel:match("%.a$") then
                    local raw = fs.read(util.join(prefix, rel)) or ""
                    if raw:find("_ZNSt3__1", 1, true) or raw:find("_ZNSt3__u", 1, true) then
                        hasLibcxx = true
                    end
                    if raw:find("_ZNSt7__cxx11", 1, true) then
                        hasLibstdcxx = true
                        hasCxx11 = true
                    end
                    if raw:find("_ZNSs", 1, true) then
                        hasLibstdcxx = true
                        hasCxx03 = true
                    end
                end
            end

            local detected = hasLibstdcxx and "libstdc++" or (hasLibcxx and "libc++" or nil)
            local cxx11Abi = hasCxx11 and 1 or (hasCxx03 and 0 or nil)
            return {
                stdlib = detected,
                mixed_stdlib = (hasLibstdcxx and hasLibcxx) or nil,
                mixed_cxx11_abi = (hasCxx11 and hasCxx03) or nil,
                max_glibcxx = maxGlibcxx,
                max_cxxabi = maxCxxabi,
                cxx11_abi = cxx11Abi,
            }
        end

        local axis = {
            name = "stdlib",
            priority = 40,
            probe_host = function(_, opts) return probe_host_libstdcxx(opts) end,
            inspect_artifact = inspect_artifact,
            slot_key_part = function(f)
                local abiTag = (f and f.cxx11_abi == 0) and "cxx03" or "cxx11"
                return "libstdcxx-" .. abiTag
            end,
            compare_host = function(art, host)
                local diags = {}
                if art.mixed_stdlib then
                    diags[#diags + 1] = {
                        code = "E_GRAPH_STDLIB_MIX",
                        message = "artifact mixes both libstdc++ and libc++ symbols/libraries",
                    }
                end
                if art.mixed_cxx11_abi then
                    diags[#diags + 1] = {
                        code = "E_CXX11_ABI_MISMATCH",
                        message = "artifact mixes both _GLIBCXX_USE_CXX11_ABI=0 and =1 archives",
                    }
                end
                if art.stdlib and host.stdlib and art.stdlib ~= host.stdlib then
                    diags[#diags + 1] = {
                        code = "E_CXX_STDLIB_MISMATCH",
                        message = "artifact uses " .. tostring(art.stdlib) .. " != target " .. tostring(host.stdlib),
                    }
                end
                if art.max_glibcxx and host.max_glibcxx and version.compare(art.max_glibcxx, host.max_glibcxx) > 0 then
                    diags[#diags + 1] = {
                        code = "E_GLIBCXX_TOO_NEW",
                        message = "artifact requires GLIBCXX_" .. art.max_glibcxx .. " > host GLIBCXX_" .. host.max_glibcxx,
                    }
                end
                if art.max_cxxabi and host.max_cxxabi and version.compare(art.max_cxxabi, host.max_cxxabi) > 0 then
                    diags[#diags + 1] = {
                        code = "E_CXXABI_TOO_NEW",
                        message = "artifact requires CXXABI_" .. art.max_cxxabi .. " > host CXXABI_" .. host.max_cxxabi,
                    }
                end
                if art.cxx11_abi ~= nil and host.cxx11_abi ~= nil and tonumber(art.cxx11_abi) ~= tonumber(host.cxx11_abi) then
                    diags[#diags + 1] = {
                        code = "E_CXX11_ABI_MISMATCH",
                        message = "_GLIBCXX_USE_CXX11_ABI mismatch: artifact=" .. tostring(art.cxx11_abi) .. " host=" .. tostring(host.cxx11_abi),
                    }
                end
                return diags
            end,
            compare_graph = function(nodes)
                local seenStd, seenCxx11 = nil, nil
                local diags = {}
                for _, n in ipairs(nodes or {}) do
                    local st = n.abi and n.abi.axes and n.abi.axes.stdlib
                    if st and st.stdlib then
                        if seenStd and seenStd ~= st.stdlib then
                            diags[#diags + 1] = {
                                code = "E_GRAPH_STDLIB_MIX",
                                message = "cannot mix C++ stdlibs '" .. seenStd .. "' and '" .. st.stdlib .. "' in one link closure",
                            }
                        end
                        seenStd = st.stdlib
                        if st.cxx11_abi ~= nil then
                            if seenCxx11 ~= nil and seenCxx11 ~= st.cxx11_abi then
                                diags[#diags + 1] = {
                                    code = "E_CXX11_ABI_MISMATCH",
                                    message = "cannot mix _GLIBCXX_USE_CXX11_ABI=0 and =1 in one link closure",
                                }
                            end
                            seenCxx11 = st.cxx11_abi
                        end
                    end
                end
                return diags
            end,
        }

        local api = {
            facts = facts,
            cxx_flags = function(opts)
                local flags = { "-stdlib=libstdc++" }
                if opts and opts.cxx11_abi == 0 then
                    flags[#flags + 1] = "-D_GLIBCXX_USE_CXX11_ABI=0"
                end
                return flags
            end,
        }
        return {
            api = api,
            abi_axes = { axis },
            services = { stdlib = { ["libstdc++"] = { name = "libstdc++", impl = api, priority = 10 } } },
        }
    end,
}
