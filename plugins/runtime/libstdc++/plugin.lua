-- GNU libstdc++ C++ Runtime ABI Axis Plugin (Boundaries #64, #66, #76, #78, #87).
-- Port-First / Store-First: inspects Store-provided `ports/gcc--gnu` (or explicit
-- target sysroot) for `libstdc++.so.6` max `GLIBCXX_` / `CXXABI_` version tags,
-- exports Store `cxx_flags` + `link_flags`, and NEVER blindly scans host `/usr/lib`!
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

        local function find_store_libstdcxx(opts)
            opts = opts or {}
            local roots = {}
            local storePort = facts.store_port
            local gccDep = storePort and scope:dep(storePort) or nil
            if gccDep then
                for _, d in ipairs(gccDep.libdirs or {}) do roots[#roots + 1] = { base = d, provider = "store", direct = true } end
                if gccDep.prefix and gccDep.prefix ~= "" then
                    roots[#roots + 1] = { base = gccDep.prefix, provider = "store", direct = false }
                end
            end
            if opts.sysroot and opts.sysroot ~= "" then
                roots[#roots + 1] = { base = opts.sysroot, provider = "sysroot", direct = false }
            end
            for _, r in ipairs(roots) do
                if r.direct then
                    local cand = util.join(r.base, "libstdc++.so.6")
                    if fs.isfile(cand) then return cand, r.provider, r.base end
                else
                    for _, rel in ipairs(facts.relative_candidates or {}) do
                        local cand = util.join(r.base, rel)
                        if fs.isfile(cand) then return cand, r.provider, util.dirname(cand) end
                    end
                end
            end
            return nil, "none", nil
        end

        local _stdcxxScanCache = {}
        local function probe_runtime(opts)
            opts = opts or {}
            local foundPath, provider, libdir = find_store_libstdcxx(opts)
            local maxGlibcxx = opts.max_glibcxx
            local maxCxxabi = opts.max_cxxabi
            if foundPath and (not maxGlibcxx or not maxCxxabi) then
                local ck = foundPath .. ":" .. tostring(fs.size(foundPath) or 0) .. ":" .. tostring(fs.mtime(foundPath) or 0)
                local hit = _stdcxxScanCache[ck]
                if not hit then
                    local raw = fs.read(foundPath)
                    hit = {
                        max_glibcxx = scan_max_tag(raw, "GLIBCXX_"),
                        max_cxxabi = scan_max_tag(raw, "CXXABI_"),
                    }
                    _stdcxxScanCache[ck] = hit
                end
                maxGlibcxx = maxGlibcxx or hit.max_glibcxx
                maxCxxabi = maxCxxabi or hit.max_cxxabi
            end
            return {
                stdlib = "libstdc++",
                has_libstdcxx = (foundPath ~= nil) or (maxGlibcxx ~= nil),
                provider = provider,
                libdir = libdir,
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
            probe_host = function(_, opts) return probe_runtime(opts) end,
            inspect_artifact = inspect_artifact,
            slot_key_part = function(f)
                local abiTag = (f and f.cxx11_abi == 0) and "cxx03" or "cxx11"
                return "libstdcxx-" .. abiTag
            end,
            compare_host = function(art, host, manifestObj)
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
                if art.stdlib and host and host.stdlib and art.stdlib ~= host.stdlib then
                    diags[#diags + 1] = {
                        code = "E_CXX_STDLIB_MISMATCH",
                        message = "artifact uses " .. tostring(art.stdlib) .. " != target " .. tostring(host.stdlib),
                    }
                end
                -- EffectiveRuntime: if Store runtime closure supplies libstdc++, compare against Store ceiling first!
                local storeRT = probe_runtime({})
                local effGlibcxx = storeRT.max_glibcxx or (host and host.max_glibcxx)
                local effCxxabi = storeRT.max_cxxabi or (host and host.max_cxxabi)
                if art.max_glibcxx and effGlibcxx and version.compare(art.max_glibcxx, effGlibcxx) > 0 then
                    diags[#diags + 1] = {
                        code = "E_GLIBCXX_TOO_NEW",
                        message = "artifact requires GLIBCXX_" .. art.max_glibcxx .. " > target/store GLIBCXX_" .. effGlibcxx,
                    }
                end
                if art.max_cxxabi and effCxxabi and version.compare(art.max_cxxabi, effCxxabi) > 0 then
                    diags[#diags + 1] = {
                        code = "E_CXXABI_TOO_NEW",
                        message = "artifact requires CXXABI_" .. art.max_cxxabi .. " > target/store CXXABI_" .. effCxxabi,
                    }
                end
                if art.cxx11_abi ~= nil and host and host.cxx11_abi ~= nil and tonumber(art.cxx11_abi) ~= tonumber(host.cxx11_abi) then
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
            link_flags = function(opts)
                local flags = {}
                local _, provider, libdir = find_store_libstdcxx(opts)
                if provider == "store" and libdir and libdir ~= "" then
                    flags[#flags + 1] = "-L" .. libdir
                    flags[#flags + 1] = "-Wl,-rpath," .. libdir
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
