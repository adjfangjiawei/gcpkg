-- LLVM libc++ C++ Runtime ABI Axis Plugin (Boundaries #64, #66, #76, #87).
-- Port-First / Store-First: prioritizes Store-built `ports/llvm-project/libcxx` (+
-- `libcxxabi` + `libunwind`) and exports Store `cxx_flags` + `link_flags`.
-- ZERO host `/usr/lib` scanning! Works cleanly on Linux, macOS, FreeBSD, and Android.
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local osApi = scope:select_service("os")
        local binfmt = scope:select_service("binfmt")
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}

        local function store_libcxx_deps()
            local sp = facts.store_ports or {}
            local libcxx = sp.libcxx and scope:dep(sp.libcxx) or nil
            local libcxxabi = sp.libcxxabi and scope:dep(sp.libcxxabi) or nil
            local libunwind = sp.libunwind and scope:dep(sp.libunwind) or nil
            return libcxx, libcxxabi, libunwind
        end

        local function has_store_or_sysroot_libcxx(opts)
            opts = opts or {}
            local libcxx = store_libcxx_deps()
            if libcxx and libcxx.prefix and libcxx.prefix ~= "" then
                return true, "store", libcxx.prefix
            end
            if opts.sysroot and opts.sysroot ~= "" then
                for _, rel in ipairs({ "lib/libc++.so.1", "lib/libc++.a", "usr/lib/libc++.1.dylib" }) do
                    local cand = util.join(opts.sysroot, rel)
                    if fs.isfile(cand) then return true, "sysroot", opts.sysroot end
                end
            end
            -- macOS 11+ (Big Sur+) keeps libc++.1.dylib inside the OS dyld shared cache.
            if osApi and osApi.facts and osApi.facts.os == "macos" then
                return true, "darwin_dyld_cache", nil
            end
            return false, "none", nil
        end

        local function cxx_flags(opts)
            opts = opts or {}
            local flags = { "-stdlib=libc++" }
            local libcxx = store_libcxx_deps()
            if libcxx and libcxx.prefix and libcxx.prefix ~= "" then
                local incV1 = util.join(libcxx.prefix, "include", "c++", "v1")
                if fs.isdir(incV1) then
                    flags[#flags + 1] = "-nostdinc++"
                    flags[#flags + 1] = "-isystem"
                    flags[#flags + 1] = incV1
                elseif type(libcxx.includes) == "table" then
                    for _, inc in ipairs(libcxx.includes) do
                        flags[#flags + 1] = "-isystem"
                        flags[#flags + 1] = inc
                    end
                end
            end
            return flags
        end

        local function link_flags(opts)
            opts = opts or {}
            local flags = { "-stdlib=libc++" }
            local libcxx, libcxxabi, libunwind = store_libcxx_deps()
            local isLinux = (osApi and osApi.facts and osApi.facts.os == "linux")
            local seen = {}
            local function add_libdir(dep)
                if not dep then return end
                local dirs = (type(dep.libdirs) == "table" and #dep.libdirs > 0)
                             and dep.libdirs
                             or (dep.prefix and { util.join(dep.prefix, "lib") } or {})
                for _, d in ipairs(dirs) do
                    if type(d) == "string" and d ~= "" and not seen[d] then
                        seen[d] = true
                        flags[#flags + 1] = "-L" .. d
                        if isLinux then flags[#flags + 1] = "-Wl,-rpath," .. d end
                    end
                end
            end
            add_libdir(libcxx)
            add_libdir(libcxxabi)
            add_libdir(libunwind)
            if libcxx then
                flags[#flags + 1] = "-lc++"
                if libcxxabi then flags[#flags + 1] = "-lc++abi" end
                if libunwind then flags[#flags + 1] = "-lunwind" end
            end
            return flags
        end

        local axis = {
            name = "stdlib",
            priority = 40,
            probe_host = function(_, opts)
                local ok, provider, pref = has_store_or_sysroot_libcxx(opts)
                return {
                    stdlib = "libc++",
                    has_libcxx = ok,
                    provider = provider,
                    store_prefix = pref,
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
            compare_host = function(art, host, manifestObj)
                local diags = {}
                if art.mixed_stdlib then
                    diags[#diags + 1] = {
                        code = "E_GRAPH_STDLIB_MIX",
                        message = "artifact mixes both libc++ and libstdc++ symbols/libraries",
                    }
                end
                if art.stdlib == "libc++" then
                    -- EffectiveRuntime = StoreRuntimeClosure(artifact) U TargetSysroot U HostKernelBoundary
                    local providedByStore = (host and host.provider == "store")
                        or (host and host.has_libcxx == true)
                        or (store_libcxx_deps() ~= nil)
                    if not providedByStore and type(manifestObj) == "table" then
                        for _, rk in ipairs(manifestObj.runtime_deps or {}) do
                            if tostring(rk):find("libcxx", 1, true) then
                                providedByStore = true; break
                            end
                        end
                    end
                    if not providedByStore and (host and host.stdlib ~= "libc++") then
                        diags[#diags + 1] = {
                            code = "E_CXX_STDLIB_MISMATCH",
                            message = "artifact requires libc++ but neither Store runtime closure (ports/llvm-project/libcxx) nor target provides libc++",
                        }
                    end
                elseif art.stdlib and host and host.stdlib and art.stdlib ~= host.stdlib then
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
            cxx_flags = cxx_flags,
            link_flags = link_flags,
            store_deps = store_libcxx_deps,
        }
        return {
            api = api,
            abi_axes = { axis },
            services = { stdlib = { ["libc++"] = { name = "libc++", impl = api, priority = 20 } } },
        }
    end,
}
