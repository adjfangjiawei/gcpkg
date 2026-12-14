-- gcpkg.sim_env -- Complete Virtual Local & Remote Environment Simulator.
--
-- Provides a coherent, deterministic, zero-real-side-effect virtual world for
-- `gcpkg formal-test` and formal verification suites:
--   1. VirtualFS          : Per-host in-memory filesystem overlay (files, dirs, symlinks,
--                           permissions, walk_files, atomic rename with crash-point hooks).
--   2. VirtualRuntimeABI  : Complete C/C++ standard library & runtime ABI state on BOTH
--                           local and remote hosts:
--                             - libc: glibc (max_glibc), musl, ucrt, darwin-libsystem, bionic (api)
--                             - C++ stdlib:
--                                 * libstdc++ (max_glibcxx, max_cxxabi, cxx11_abi 0|1, store vs system)
--                                 * libc++    (abi_version 1|2, store vs sysroot vs darwin_dyld_cache)
--                                 * msvc-stl  (crt_linkage MD|MT|MDd|MTd, toolset)
--                             - Cross-host & link-closure ABI compatibility checker catching:
--                               E_CXX_STDLIB_MISMATCH, E_CXX11_ABI_MISMATCH, E_GLIBCXX_TOO_OLD,
--                               E_GLIBC_TOO_OLD, E_MSVC_CRT_MIX, E_LIBC_MISMATCH.
--   3. VirtualHardware    : Per-host GPU/accelerator & CPU ISA simulator (NVIDIA CUDA driver,
--                           Vulkan ICD, ROCm, Metal) — directly simulates Boundary #24
--                           (GPU-less local build host -> GPU-equipped remote target host!).
--   4. VirtualPkgDB       : Stateful virtual OS package manager (`apt`/`dnf`/`pacman`/`brew`)
--                           with rdepends, drift, and Boundary #79 protection checks.
--   5. VirtualStore       : Full in-memory Store with two-phase atomic commit (`incoming` ->
--                           `pkg` -> `manifest`), power-loss crash injection & orphan recovery,
--                           live run leases (`E_PORT_IN_USE`), and content tamper detection
--                           (`E_ARTIFACT_CONTENT_CONFLICT`).
--   6. VirtualRemoteWorld : Multi-host local + remote network & transport simulator supporting
--                           SSH/HTTP/CAS transfers, leaf-first remote deploy, mid-transfer
--                           remote crashes (`remote_crash`), network partitions (`network_down`),
--                           and post-deploy remote C++ stdlib / GPU ABI verification!
local util = require("gcpkg.util")
local fs_real = require("gcpkg.fs")
local version = require("gcpkg.version")
local M = {}

local function norm_path(p)
    local s = tostring(p or ""):gsub("\\", "/")
    if #s > 1 then s = s:gsub("/+$", "") end
    return s
end

-- ============================================================================
-- 0. IntentLedger: Structured Intent Recording for Every External Interaction
-- ============================================================================
-- Principle: Under formal verification, EVERY external interaction degrades
-- strictly into (1) in-memory table lookup in `sim_env` + (2) immutable
-- structured intent recording in `IntentLedger` (canonically hashable & diffable).
function M.new_intent_ledger()
    local entries = {}
    local byKind = {}
    local ledger = { entries = entries, by_kind = byKind }

    function ledger:record(host, portId, kind, target, detail, outcome)
        local item = {
            seq = #entries + 1,
            host = tostring(host or "local"),
            port_id = tostring(portId or ""),
            kind = tostring(kind or "unknown"),
            target = tostring(target or ""),
            detail = util.deepcopy(detail or {}),
            outcome = tostring(outcome or "ok"),
        }
        entries[#entries + 1] = item
        byKind[item.kind] = (byKind[item.kind] or 0) + 1
        return item
    end

    function ledger:for_port(portId)
        local out = {}
        for _, e in ipairs(entries) do
            if e.port_id == portId then out[#out + 1] = e end
        end
        return out
    end

    function ledger:summary()
        return { total = #entries, by_kind = util.deepcopy(byKind) }
    end

    function ledger:digest(portId)
        local list = portId and self:for_port(portId) or entries
        local norm = {}
        for _, e in ipairs(list) do
            norm[#norm + 1] = {
                host = e.host,
                port_id = e.port_id,
                kind = e.kind,
                target = e.target,
                detail = e.detail,
                outcome = e.outcome,
            }
        end
        return util.canonical_hash("gcpkg.intent_ledger.v1", norm)
    end

    function ledger:diff(otherLedger, portId)
        local aList = portId and self:for_port(portId) or entries
        local bList = (otherLedger and (portId and otherLedger:for_port(portId) or otherLedger.entries)) or {}
        local function sig_set(list)
            local s = {}
            for _, e in ipairs(list) do
                s[e.host .. "|" .. e.kind .. "|" .. e.target .. "|" .. e.outcome] = true
            end
            return s
        end
        local sa, sb = sig_set(aList), sig_set(bList)
        local added, removed = {}, {}
        for k in pairs(sb) do if not sa[k] then added[#added + 1] = k end end
        for k in pairs(sa) do if not sb[k] then removed[#removed + 1] = k end end
        table.sort(added); table.sort(removed)
        local otherDig = otherLedger and otherLedger:digest(portId) or ""
        return {
            changed = (#added > 0 or #removed > 0 or self:digest(portId) ~= otherDig),
            added = added,
            removed = removed,
        }
    end

    return ledger
end

-- ============================================================================
-- 1. VirtualFS: Isolated Per-Host In-Memory Filesystem Overlay
-- ============================================================================
function M.new_virtual_fs(opts)
    opts = opts or {}
    local files = {}      -- path -> { content = string, mode = number, symlink = string|nil }
    local dirs = { ["/"] = true }
    local trace = opts.trace or {}
    local intents = opts.intents
    local activePortRef = opts.active_port_ref
    local fallbackRead = (opts.allow_real_read ~= false)
    local hostName = opts.host_name or "local"
    local allowedReadRoots = {}
    for _, rr in ipairs(opts.allowed_real_read_roots or {}) do
        local nr = norm_path(rr)
        if nr ~= "" then allowedReadRoots[#allowedReadRoots + 1] = nr end
    end

    local PROTECTED_HOST_PREFIXES = {
        "/etc", "/usr", "/bin", "/sbin", "/lib", "/lib64", "/proc", "/sys", "/dev", "/boot",
        "c:/windows", "c:/program files", "c:/program files (x86)", "c:/programdata",
    }
    local function can_real_read(p)
        if not fallbackRead then return false end
        local np = norm_path(p)
        local low = np:lower()
        for _, bad in ipairs(PROTECTED_HOST_PREFIXES) do
            if low == bad or low:sub(1, #bad + 1) == (bad .. "/") then
                return false
            end
        end
        if #allowedReadRoots > 0 then
            for _, rr in ipairs(allowedReadRoots) do
                if np == rr or np:sub(1, #rr + 1) == (rr .. "/") then
                    return true
                end
            end
            return false
        end
        return true
    end

    local function rec(op, path, extra)
        local np = norm_path(path)
        trace[#trace + 1] = { host = hostName, op = op, path = np, extra = extra }
        if intents then
            intents:record(hostName, activePortRef and activePortRef.current or "", op, np, { extra = extra }, "ok")
        end
    end

    local function ensure_parents(p)
        local cur = norm_path(p)
        while true do
            local parent = cur:match("^(.+)/[^/]+$")
            if not parent or parent == "" or parent == cur then break end
            dirs[parent] = true
            cur = parent
        end
    end

    local vfs = {}
    vfs._files = files
    vfs._dirs = dirs
    vfs._trace = trace

    function vfs.exists(p)
        local np = norm_path(p)
        if files[np] ~= nil or dirs[np] == true then return true end
        return can_real_read(p) and fs_real.exists(p) or false
    end

    function vfs.isfile(p)
        local np = norm_path(p)
        if files[np] ~= nil then return true end
        if dirs[np] == true then return false end
        return can_real_read(p) and fs_real.isfile(p) or false
    end

    function vfs.isdir(p)
        local np = norm_path(p)
        if dirs[np] == true then return true end
        if files[np] ~= nil then return false end
        return can_real_read(p) and fs_real.isdir(p) or false
    end

    function vfs.is_symlink(p)
        local np = norm_path(p)
        if files[np] ~= nil then return files[np].symlink ~= nil end
        return can_real_read(p) and fs_real.is_symlink(p) or false
    end

    function vfs.read(p)
        local np = norm_path(p)
        if files[np] ~= nil then return files[np].content end
        if can_real_read(p) then return fs_real.read(p) end
        return nil
    end

    function vfs.read_head(p, n)
        local data = vfs.read(p)
        if type(data) ~= "string" then return nil end
        return data:sub(1, tonumber(n) or 64)
    end

    function vfs.readlink(p)
        local np = norm_path(p)
        if files[np] ~= nil then return files[np].symlink end
        if can_real_read(p) and fs_real.readlink then return fs_real.readlink(p) end
        return nil
    end

    function vfs.size(p)
        local np = norm_path(p)
        if files[np] ~= nil then return #(files[np].content or "") end
        if can_real_read(p) and fs_real.size then return fs_real.size(p) end
        return 0
    end

    function vfs.sha256_file(p)
        local data = vfs.read(p)
        if type(data) ~= "string" then return nil end
        return util.sha256(data)
    end

    local function lex_clean(p)
        local s = norm_path(p)
        local prefix = ""
        if s:sub(1, 1) == "/" then
            prefix = "/"
            s = s:sub(2)
        elseif s:match("^[A-Za-z]:") then
            prefix = s:sub(1, 2) .. "/"
            s = s:sub(3):gsub("^/+", "")
        end
        local stack = {}
        for seg in s:gmatch("[^/]+") do
            if seg == ".." then
                if #stack > 0 then stack[#stack] = nil end
            elseif seg ~= "." and seg ~= "" then
                stack[#stack + 1] = seg
            end
        end
        if prefix == "/" then return "/" .. table.concat(stack, "/") end
        return prefix .. table.concat(stack, "/")
    end

    function vfs.realpath(p)
        local cur = lex_clean(p)
        for _ = 1, 16 do
            local e = files[cur]
            if not e or not e.symlink then break end
            local tgt = norm_path(e.symlink)
            if tgt:sub(1, 1) == "/" or tgt:match("^[A-Za-z]:") then
                cur = lex_clean(tgt)
            else
                local parent = cur:match("^(.+)/[^/]+$") or "/"
                cur = lex_clean(parent .. "/" .. tgt)
            end
        end
        return cur
    end

    function vfs.walk_tree(root)
        local nr = norm_path(root)
        local prefix = nr .. "/"
        local out = {}
        for _, rel in ipairs(vfs.walk_files(nr)) do
            local e = files[prefix .. rel]
            out[#out + 1] = {
                path = rel,
                type = (e and e.symlink ~= nil) and "symlink" or "file",
                target = e and e.symlink or nil,
                size = (e and e.content) and #e.content or 0,
            }
        end
        return out
    end

    function vfs.mkdirs(p)
        local np = norm_path(p)
        dirs[np] = true
        ensure_parents(np)
        rec("fs.mkdirs", np)
        return true
    end

    function vfs.write(p, data, mode)
        local np = norm_path(p)
        ensure_parents(np)
        files[np] = { content = tostring(data or ""), mode = mode or 420 }
        rec("fs.write", np, #files[np].content)
        return true
    end

    function vfs.symlink(target, linkPath)
        local np = norm_path(linkPath)
        ensure_parents(np)
        files[np] = { content = tostring(target or ""), mode = 511, symlink = tostring(target or "") }
        rec("fs.symlink", np, tostring(target or ""))
        return true
    end

    function vfs.copy(src, dst)
        local ns, nd = norm_path(src), norm_path(dst)
        ensure_parents(nd)
        local data = files[ns] and files[ns].content or (can_real_read(src) and fs_real.read(src)) or ("<virtual-copy:" .. ns .. ">")
        files[nd] = { content = data, mode = (files[ns] and files[ns].mode) or 420 }
        rec("fs.copy", nd, ns)
        return true
    end

    function vfs.copy_tree(src, dst)
        local ns, nd = norm_path(src), norm_path(dst)
        dirs[nd] = true
        ensure_parents(nd)
        local prefix = ns .. "/"
        local copied = {}
        for k, v in pairs(files) do
            if k:sub(1, #prefix) == prefix then
                copied[#copied + 1] = { rel = k:sub(#prefix + 1), entry = util.deepcopy(v) }
            end
        end
        for _, item in ipairs(copied) do
            local target = nd .. "/" .. item.rel
            ensure_parents(target)
            files[target] = item.entry
        end
        rec("fs.copy_tree", nd, ns)
        return true
    end

    function vfs.rename(src, dst)
        local ns, nd = norm_path(src), norm_path(dst)
        ensure_parents(nd)
        if files[ns] ~= nil then
            files[nd] = files[ns]
            files[ns] = nil
            rec("fs.rename", nd, ns)
            return true
        end
        if dirs[ns] == true then
            dirs[nd] = true
            dirs[ns] = nil
            local prefix = ns .. "/"
            local moveFiles, moveDirs = {}, {}
            for k, v in pairs(files) do
                if k:sub(1, #prefix) == prefix then
                    moveFiles[#moveFiles + 1] = { old = k, new = nd .. "/" .. k:sub(#prefix + 1), v = v }
                end
            end
            for k in pairs(dirs) do
                if k:sub(1, #prefix) == prefix then
                    moveDirs[#moveDirs + 1] = { old = k, new = nd .. "/" .. k:sub(#prefix + 1) }
                end
            end
            for _, mf in ipairs(moveFiles) do files[mf.old] = nil; files[mf.new] = mf.v end
            for _, md in ipairs(moveDirs) do dirs[md.old] = nil; dirs[md.new] = true end
            rec("fs.rename_dir", nd, ns)
            return true
        end
        return false
    end

    function vfs.rm(p)
        local np = norm_path(p)
        files[np] = nil
        dirs[np] = nil
        local prefix = np .. "/"
        local delF, delD = {}, {}
        for k in pairs(files) do if k:sub(1, #prefix) == prefix then delF[#delF + 1] = k end end
        for k in pairs(dirs) do if k:sub(1, #prefix) == prefix then delD[#delD + 1] = k end end
        for _, k in ipairs(delF) do files[k] = nil end
        for _, k in ipairs(delD) do dirs[k] = nil end
        rec("fs.rm", np)
        return 0
    end

    function vfs.chmod(p, mode)
        local np = norm_path(p)
        if files[np] then files[np].mode = mode end
        rec("fs.chmod", np, mode)
        return true
    end

    function vfs.listdir(p)
        local np = norm_path(p)
        local prefix = (np == "/") and "/" or (np .. "/")
        local seen, out = {}, {}
        for k in pairs(files) do
            if k:sub(1, #prefix) == prefix then
                local child = k:sub(#prefix + 1):match("^([^/]+)")
                if child and not seen[child] then seen[child] = true; out[#out + 1] = child end
            end
        end
        for k in pairs(dirs) do
            if k ~= np and k:sub(1, #prefix) == prefix then
                local child = k:sub(#prefix + 1):match("^([^/]+)")
                if child and not seen[child] then seen[child] = true; out[#out + 1] = child end
            end
        end
        if can_real_read(p) and fs_real.isdir(p) then
            for _, child in ipairs(fs_real.listdir(p) or {}) do
                if not seen[child] then seen[child] = true; out[#out + 1] = child end
            end
        end
        table.sort(out)
        return out
    end

    function vfs.walk_files(root)
        local nr = norm_path(root)
        local prefix = nr .. "/"
        local out = {}
        for k in pairs(files) do
            if k:sub(1, #prefix) == prefix then
                out[#out + 1] = k:sub(#prefix + 1)
            end
        end
        table.sort(out)
        return out
    end

    function vfs.tree_digest(root)
        local nr = norm_path(root)
        local rels = vfs.walk_files(nr)
        local entries = {}
        for _, rel in ipairs(rels) do
            local e = files[nr .. "/" .. rel]
            entries[#entries + 1] = {
                rel = rel,
                mode = e.mode or 420,
                symlink = e.symlink,
                sha256 = util.sha256(e.content or ""),
            }
        end
        return util.canonical_hash("gcpkg.sim.tree.v1", entries)
    end

    return vfs
end

-- ============================================================================
-- 2. Virtual C / C++ Runtime ABI State & Compatibility Verifier
-- ============================================================================
local DEFAULT_RUNTIME_BY_PROFILE = {
    ["linux-glibc-libstdc++"] = {
        os = "linux", arch = "x86_64",
        libc = "glibc", max_glibc = "2.38",
        stdlib = "libstdc++", max_glibcxx = "3.4.32", max_cxxabi = "1.3.15", cxx11_abi = 1,
        stdlib_provider = "system",
        dynamic_linker = "/lib64/ld-linux-x86-64.so.2",
    },
    ["linux-glibc-old"] = {
        os = "linux", arch = "x86_64",
        libc = "glibc", max_glibc = "2.31",
        stdlib = "libstdc++", max_glibcxx = "3.4.28", max_cxxabi = "1.3.12", cxx11_abi = 1,
        stdlib_provider = "system",
        dynamic_linker = "/lib64/ld-linux-x86-64.so.2",
    },
    ["linux-musl-libc++"] = {
        os = "linux", arch = "x86_64",
        libc = "musl", musl_version = "1.2.4",
        stdlib = "libc++", libcxx_abi_version = 1,
        stdlib_provider = "store",
        dynamic_linker = "/lib/ld-musl-x86_64.so.1",
    },
    ["windows-ucrt-msvc"] = {
        os = "windows", arch = "x86_64",
        libc = "ucrt", ucrt_version = "10.0.22621",
        stdlib = "msvc-stl", crt_linkage = "MD", toolset = "v143",
        stdlib_provider = "system",
        dynamic_linker = "C:/Windows/System32/ntdll.dll",
    },
    ["macos-darwin-libc++"] = {
        os = "macos", arch = "aarch64",
        libc = "darwin-libsystem", macos_version = "14.4",
        stdlib = "libc++", libcxx_abi_version = 1,
        stdlib_provider = "darwin_dyld_cache",
        dynamic_linker = "/usr/lib/dyld",
    },
    ["android-bionic-libc++"] = {
        os = "android", arch = "aarch64",
        libc = "bionic", api = 29,
        stdlib = "libc++", libcxx_abi_version = 1,
        stdlib_provider = "store",
        dynamic_linker = "/system/bin/linker64",
    },
}

local function build_runtime_state(facts)
    facts = facts or {}
    local osName = tostring(facts.os or "linux")
    local arch = tostring(facts.arch or "x86_64")
    local libc = facts.libc
    local stdlib = facts.stdlib
    if not libc then
        if osName == "windows" then libc = "ucrt"
        elseif osName == "macos" then libc = "darwin-libsystem"
        elseif osName == "android" then libc = "bionic"
        elseif osName == "freebsd" then libc = "freebsd-libc"
        else libc = "glibc" end
    end
    if not stdlib then
        if osName == "windows" then stdlib = "msvc-stl"
        elseif osName == "macos" or osName == "freebsd" or osName == "android" or libc == "musl" then stdlib = "libc++"
        else stdlib = "libstdc++" end
    end

    local rt = {
        os = osName,
        arch = arch,
        libc = libc,
        max_glibc = facts.max_glibc or ((libc == "glibc") and "2.38" or nil),
        musl_version = facts.musl_version or ((libc == "musl") and "1.2.4" or nil),
        api = facts.api or ((osName == "android") and 29 or nil),
        stdlib = stdlib,
        max_glibcxx = facts.max_glibcxx or ((stdlib == "libstdc++") and "3.4.32" or nil),
        max_cxxabi = facts.max_cxxabi or ((stdlib == "libstdc++") and "1.3.15" or nil),
        cxx11_abi = (facts.cxx11_abi ~= nil) and tonumber(facts.cxx11_abi) or ((stdlib == "libstdc++") and 1 or nil),
        libcxx_abi_version = facts.libcxx_abi_version or ((stdlib == "libc++") and 1 or nil),
        crt_linkage = facts.crt_linkage or ((stdlib == "msvc-stl") and "MD" or nil),
        stdlib_provider = facts.stdlib_provider or ((stdlib == "libc++" and osName == "macos") and "darwin_dyld_cache" or "system"),
        -- Store-installed C++ runtime libraries (populated when e.g. ports/llvm-project/libcxx or
        -- ports/gcc--gnu is formally installed in this host's virtual store!)
        store_runtimes = {},
    }
    return rt
end

-- Check whether an artifact's C/C++ stdlib, libc, and GPU ABI requirements are satisfied on `targetHost`.
-- Returns `ok, diagnostics` (each diag has `{ code, message }`).
function M.check_host_abi_compat(artAbi, targetHost)
    local diags = {}
    if type(artAbi) ~= "table" or not targetHost then return true, diags end
    local rt = targetHost.runtime
    local hw = targetHost.hardware

    if artAbi.os and rt.os and artAbi.os ~= rt.os then
        diags[#diags + 1] = { code = "E_OS_MISMATCH", message = "artifact os=" .. tostring(artAbi.os) .. " != host os=" .. tostring(rt.os) }
    end
    if artAbi.arch and rt.arch and artAbi.arch ~= rt.arch then
        diags[#diags + 1] = { code = "E_ARCH_MISMATCH", message = "artifact arch=" .. tostring(artAbi.arch) .. " != host arch=" .. tostring(rt.arch) }
    end

    -- 1. C runtime (`libc`) compatibility
    if artAbi.libc and rt.libc and artAbi.libc ~= rt.libc then
        diags[#diags + 1] = { code = "E_LIBC_MISMATCH", message = "artifact libc=" .. tostring(artAbi.libc) .. " != host libc=" .. tostring(rt.libc) }
    elseif artAbi.libc == "glibc" and artAbi.min_glibc and rt.max_glibc then
        if version.compare(artAbi.min_glibc, rt.max_glibc) > 0 then
            diags[#diags + 1] = {
                code = "E_GLIBC_TOO_OLD",
                message = "artifact requires GLIBC_" .. tostring(artAbi.min_glibc) .. " > host max GLIBC_" .. tostring(rt.max_glibc),
            }
        end
    end

    -- 2. C++ Standard Library (`libstdc++` / `libc++` / `msvc-stl`) state compatibility!
    if artAbi.stdlib then
        local storeStd = rt.store_runtimes and rt.store_runtimes[artAbi.stdlib] or nil
        if artAbi.stdlib == "libstdc++" then
            if rt.stdlib ~= "libstdc++" and not storeStd then
                diags[#diags + 1] = {
                    code = "E_CXX_STDLIB_MISMATCH",
                    message = "artifact requires libstdc++ but host '" .. tostring(targetHost.name) .. "' provides " .. tostring(rt.stdlib) .. " (and no store libstdc++ deployed)",
                }
            else
                local effMaxGlibcxx = (storeStd and storeStd.max_glibcxx) or rt.max_glibcxx
                local effMaxCxxabi = (storeStd and storeStd.max_cxxabi) or rt.max_cxxabi
                local effCxx11 = (storeStd and storeStd.cxx11_abi ~= nil) and storeStd.cxx11_abi or rt.cxx11_abi
                if artAbi.min_glibcxx and effMaxGlibcxx and version.compare(artAbi.min_glibcxx, effMaxGlibcxx) > 0 then
                    diags[#diags + 1] = {
                        code = "E_GLIBCXX_TOO_OLD",
                        message = "artifact requires GLIBCXX_" .. tostring(artAbi.min_glibcxx)
                                  .. " > host '" .. tostring(targetHost.name) .. "' max GLIBCXX_" .. tostring(effMaxGlibcxx)
                                  .. " (deploy store libstdc++ or lower toolchain ABI)",
                    }
                end
                if artAbi.min_cxxabi and effMaxCxxabi and version.compare(artAbi.min_cxxabi, effMaxCxxabi) > 0 then
                    diags[#diags + 1] = {
                        code = "E_GLIBCXX_TOO_OLD",
                        message = "artifact requires CXXABI_" .. tostring(artAbi.min_cxxabi)
                                  .. " > host max CXXABI_" .. tostring(effMaxCxxabi),
                    }
                end
                if artAbi.cxx11_abi ~= nil and effCxx11 ~= nil and tonumber(artAbi.cxx11_abi) ~= tonumber(effCxx11) then
                    diags[#diags + 1] = {
                        code = "E_CXX11_ABI_MISMATCH",
                        message = "artifact _GLIBCXX_USE_CXX11_ABI=" .. tostring(artAbi.cxx11_abi)
                                  .. " != host " .. tostring(effCxx11),
                    }
                end
            end
        elseif artAbi.stdlib == "libc++" then
            if rt.stdlib ~= "libc++" and not storeStd then
                diags[#diags + 1] = {
                    code = "E_CXX_STDLIB_MISMATCH",
                    message = "artifact requires libc++ but host '" .. tostring(targetHost.name) .. "' has " .. tostring(rt.stdlib) .. " and no store libc++ deployed",
                }
            end
        elseif artAbi.stdlib == "msvc-stl" then
            if rt.stdlib ~= "msvc-stl" then
                diags[#diags + 1] = {
                    code = "E_CXX_STDLIB_MISMATCH",
                    message = "artifact requires msvc-stl != host " .. tostring(rt.stdlib),
                }
            elseif artAbi.crt_linkage and rt.crt_linkage and artAbi.crt_linkage ~= rt.crt_linkage then
                diags[#diags + 1] = {
                    code = "E_MSVC_CRT_MIX",
                    message = "artifact MSVC CRT /" .. tostring(artAbi.crt_linkage) .. " != host /" .. tostring(rt.crt_linkage),
                }
            end
        end
    end

    -- 3. Hardware / GPU Accelerator Contract (Boundary #24!)
    if artAbi.requires_cuda then
        if not hw or not hw.nvidia_driver then
            diags[#diags + 1] = {
                code = "E_GPU_DRIVER_MISSING",
                message = "artifact requires CUDA " .. tostring(artAbi.cuda_version or "?")
                          .. " but host '" .. tostring(targetHost.name) .. "' has no NVIDIA driver",
            }
        elseif artAbi.min_nvidia_driver and version.compare(artAbi.min_nvidia_driver, hw.nvidia_driver) > 0 then
            diags[#diags + 1] = {
                code = "E_CUDA_DRIVER_TOO_OLD",
                message = "artifact requires NVIDIA driver >= " .. tostring(artAbi.min_nvidia_driver)
                          .. " > host driver " .. tostring(hw.nvidia_driver),
            }
        end
    end

    return (#diags == 0), diags
end

-- Check single link closure consistency across all formally installed C++ artifacts
function M.check_link_closure_stdlib(abiList)
    local diags = {}
    local seenStdlib, seenCxx11, seenCrt = nil, nil, nil
    for _, item in ipairs(abiList or {}) do
        local a = item.abi or item
        if a and a.stdlib then
            if seenStdlib and seenStdlib ~= a.stdlib then
                diags[#diags + 1] = {
                    code = "E_CXX_STDLIB_MISMATCH",
                    message = "link closure mixes C++ stdlib '" .. tostring(seenStdlib) .. "' and '" .. tostring(a.stdlib) .. "' (" .. tostring(item.port_id or "?") .. ")",
                }
            end
            seenStdlib = a.stdlib
            if a.stdlib == "libstdc++" and a.cxx11_abi ~= nil then
                if seenCxx11 ~= nil and seenCxx11 ~= tonumber(a.cxx11_abi) then
                    diags[#diags + 1] = {
                        code = "E_CXX11_ABI_MISMATCH",
                        message = "link closure mixes _GLIBCXX_USE_CXX11_ABI=0 and 1",
                    }
                end
                seenCxx11 = tonumber(a.cxx11_abi)
            end
            if a.stdlib == "msvc-stl" and a.crt_linkage then
                if seenCrt and seenCrt ~= a.crt_linkage then
                    diags[#diags + 1] = {
                        code = "E_MSVC_CRT_MIX",
                        message = "link closure mixes MSVC /" .. tostring(seenCrt) .. " and /" .. tostring(a.crt_linkage),
                    }
                end
                seenCrt = a.crt_linkage
            end
        end
    end
    return (#diags == 0), diags
end

-- ============================================================================
-- 3. Virtual OS Package Manager (`apt`/`dnf`/`brew`) with Boundary #79 State
-- ============================================================================
function M.new_virtual_pkg_db(opts)
    opts = opts or {}
    local db = {
        manager = opts.manager or "apt",
        host_name = opts.host_name or "local",
        intents = opts.intents,
        active_port_ref = opts.active_port_ref,
        packages = util.deepcopy(opts.initial_packages or {}),
        history = {},
    }

    local function rec_pkg(op, pkg, detail, outcome)
        if db.intents then
            db.intents:record(db.host_name, db.active_port_ref and db.active_port_ref.current or "",
                "host.pkg_" .. op, tostring(pkg), util.merge({ manager = db.manager }, detail or {}), outcome or "ok")
        end
    end

    function db:is_installed(pkg)
        local ok = self.packages[pkg] ~= nil
        rec_pkg("query", pkg, { present = ok }, "ok")
        return ok
    end

    function db:query(pkg)
        local v = self.packages[pkg]
        rec_pkg("query", pkg, { present = (v ~= nil), version = v and v.version or nil }, "ok")
        return v
    end

    function db:install(pkg, ver, iOpts)
        iOpts = iOpts or {}
        if iOpts.faults and iOpts.faults.network_down and not iOpts.cached then
            rec_pkg("install", pkg, { version = ver }, "blocked_fault")
            error("E_NETWORK_UNAVAILABLE: virtual " .. self.manager .. " cannot install '" .. tostring(pkg) .. "' while network_down")
        end
        if not iOpts.allow_host_install and not self.packages[pkg] then
            rec_pkg("install", pkg, { version = ver }, "blocked_policy")
            error("E_HOST_MUTATION_REQUIRED: host package '" .. tostring(pkg) .. "' missing; requires --allow-host-install")
        end
        if not self.packages[pkg] then
            self.packages[pkg] = {
                version = ver or "1.0.0-virtual",
                installed_by_gcpkg = true,
                rdepends = {},
            }
            self.history[#self.history + 1] = { op = "install", pkg = pkg, version = self.packages[pkg].version }
            rec_pkg("install", pkg, { version = self.packages[pkg].version }, "ok")
        else
            rec_pkg("install", pkg, { version = self.packages[pkg].version }, "already_present")
        end
        return self.packages[pkg]
    end

    function db:drift_or_delete(pkg, newVer)
        if newVer == nil then
            self.packages[pkg] = nil
            self.history[#self.history + 1] = { op = "host_drift_deleted", pkg = pkg }
        else
            self.packages[pkg] = { version = newVer, installed_by_gcpkg = false, rdepends = {} }
            self.history[#self.history + 1] = { op = "host_drift_changed", pkg = pkg, version = newVer }
        end
    end

    function db:try_remove(pkg, rOpts)
        rOpts = rOpts or {}
        local rec = self.packages[pkg]
        if not rec then return true, "absent" end
        local protected = false
        local reason = nil
        if not rec.installed_by_gcpkg then
            protected, reason = true, "pre-existing user/OS package"
        elseif #(rec.rdepends or {}) > 0 then
            protected, reason = true, "OS rdepends exist: " .. table.concat(rec.rdepends, ",")
        elseif rOpts.other_store_unreachable or (rOpts.faults and (rOpts.faults.other_store_unreachable or rOpts.faults.host_pkg_protected)) then
            protected, reason = true, "sibling store unreachable or host package protected (Boundary #79)"
        end
        if protected then
            if rOpts.strict_purge_host then
                error("E_HOST_PACKAGE_PROTECTED: refusing to remove '" .. tostring(pkg) .. "': " .. tostring(reason))
            end
            self.history[#self.history + 1] = { op = "keep_protected", pkg = pkg, reason = reason }
            return false, reason
        end
        self.packages[pkg] = nil
        self.history[#self.history + 1] = { op = "remove", pkg = pkg }
        return true, "removed"
    end

    return db
end

-- ============================================================================
-- 4. Virtual Store with Two-Phase Atomic Commit, Crash Recovery & Leases
-- ============================================================================
function M.new_virtual_store(vfs, storeRoot, opts)
    opts = opts or {}
    storeRoot = norm_path(storeRoot or "/__gcpkg_sim__/store")
    local st = {
        root = storeRoot,
        vfs = vfs,
        manifests = {},      -- output_key -> manifest table
        leases = {},         -- output_key -> { [lease_id] = { pid, host } }
        tx_log = {},
        provenance = {},     -- derivation_key -> list of build records
    }
    vfs.mkdirs(storeRoot .. "/pkg")
    vfs.mkdirs(storeRoot .. "/manifest")
    vfs.mkdirs(storeRoot .. "/.gcpkg/incoming")

    function st:pkg_dir(key) return self.root .. "/pkg/" .. tostring(key) end
    function st:manifest_path(key) return self.root .. "/manifest/" .. tostring(key) .. ".json" end
    function st:has_committed(key) return self.manifests[key] ~= nil and self.vfs.isfile(self:manifest_path(key)) end

    -- Two-phase atomic commit with optional `power_loss` crash injection between pkg & manifest publish!
    function st:commit_staged(txId, outputKey, stageDir, manifestObj, commitOpts)
        commitOpts = commitOpts or {}
        local pkgDst = self:pkg_dir(outputKey)
        local manTmp = self.root .. "/manifest/." .. tostring(outputKey) .. "." .. tostring(txId) .. ".tmp"
        local manDst = self:manifest_path(outputKey)

        local stagedFiles = self.vfs.walk_files(stageDir)
        if #stagedFiles == 0 and not (manifestObj and manifestObj.meta_only == true) then
            error("E_ARTIFACT_EMPTY: staged output for '" .. tostring(outputKey)
                  .. "' contains zero files (empty/no-op formal_install forbidden unless meta_only=true)")
        end

        local contentDigest = self.vfs.tree_digest(stageDir)
        manifestObj = util.deepcopy(manifestObj or {})
        manifestObj.key = outputKey
        manifestObj.prefix = pkgDst
        manifestObj.content_digest = contentDigest
        manifestObj.manifest_digest = util.canonical_hash("gcpkg.sim.manifest.v1", manifestObj)

        -- Check immutability / content conflict if key already committed!
        if self:has_committed(outputKey) then
            local existing = self.manifests[outputKey]
            if existing.content_digest ~= contentDigest then
                error("E_ARTIFACT_CONTENT_CONFLICT: output_key '" .. tostring(outputKey)
                      .. "' content mismatch (" .. tostring(existing.content_digest) .. " vs " .. tostring(contentDigest) .. ")")
            end
            return existing
        end

        self.tx_log[#self.tx_log + 1] = { tx_id = txId, state = "preparing", key = outputKey }
        -- Phase 1: atomic rename staged pkg -> pkg/<key>
        self.vfs.rename(stageDir, pkgDst)
        self.tx_log[#self.tx_log + 1] = { tx_id = txId, state = "pkg_committed", key = outputKey }

        -- Fault injection point: power loss between pkg rename and manifest publish!
        if commitOpts.faults and (commitOpts.faults.power_loss or commitOpts.faults.crash_before_manifest) then
            self.tx_log[#self.tx_log + 1] = { tx_id = txId, state = "CRASHED_BEFORE_MANIFEST", key = outputKey }
            error("E_TRANSACTION_ABORTED: simulated power_loss after pkg rename before manifest publish (tx=" .. tostring(txId) .. ")")
        end

        -- Phase 2: atomic write tmp manifest -> rename manifest/<key>.json
        self.vfs.write(manTmp, util.canonical_encode(manifestObj))
        self.vfs.rename(manTmp, manDst)
        self.manifests[outputKey] = manifestObj
        self.tx_log[#self.tx_log + 1] = { tx_id = txId, state = "committed", key = outputKey }
        return manifestObj
    end

    -- Verify store integrity: zero dangling manifests, every committed manifest matches VFS tree digest!
    function st:verify_integrity()
        local errs = {}
        for k, m in pairs(self.manifests) do
            if not self.vfs.isdir(self:pkg_dir(k)) then
                errs[#errs + 1] = "E_ARTIFACT_CORRUPT: committed manifest '" .. tostring(k) .. "' missing pkg directory"
            else
                local actual = self.vfs.tree_digest(self:pkg_dir(k))
                if m.content_digest and actual ~= m.content_digest then
                    errs[#errs + 1] = "E_ARTIFACT_CONTENT_CONFLICT: tampered artifact '" .. tostring(k) .. "' (expected " .. tostring(m.content_digest) .. ", got " .. tostring(actual) .. ")"
                end
            end
            for _, depKey in ipairs(m.runtime_dep_keys or {}) do
                if not self:has_committed(depKey) then
                    errs[#errs + 1] = "E_DANGLING_DEPENDENCY: committed '" .. tostring(k) .. "' references uncommitted dep '" .. tostring(depKey) .. "'"
                end
            end
        end
        return (#errs == 0), errs
    end

    -- Crash recovery: sweeps orphaned pkg/<key> that have NO committed manifest/<key>.json
    function st:recover_orphans()
        local swept = {}
        for _, child in ipairs(self.vfs.listdir(self.root .. "/pkg")) do
            if not self:has_committed(child) then
                self.vfs.rm(self:pkg_dir(child))
                swept[#swept + 1] = child
            end
        end
        return swept
    end

    function st:acquire_lease(outputKey, leaseId, holder)
        self.leases[outputKey] = self.leases[outputKey] or {}
        self.leases[outputKey][leaseId] = holder or { pid = 99999, alive = true }
    end

    function st:uninstall(outputKey, uOpts)
        uOpts = uOpts or {}
        local held = self.leases[outputKey]
        if (held and next(held) ~= nil) or (uOpts.faults and uOpts.faults.lease_held) then
            error("E_PORT_IN_USE: cannot uninstall '" .. tostring(outputKey) .. "' while live run lease is held")
        end
        self.manifests[outputKey] = nil
        self.vfs.rm(self:manifest_path(outputKey))
        self.vfs.rm(self:pkg_dir(outputKey))
        return true
    end

    return st
end

-- ============================================================================
-- 5. VirtualHost: Complete Simulated Machine (Local OR Remote!)
-- ============================================================================
function M.new_virtual_host(name, spec)
    spec = spec or {}
    local facts = util.deepcopy(spec.facts or {})
    local rt = build_runtime_state(facts)
    local trace = spec.trace or {}
    local intents = spec.intents
    local activePortRef = spec.active_port_ref
    local vfs = M.new_virtual_fs({
        host_name = name,
        trace = trace,
        intents = intents,
        active_port_ref = activePortRef,
        allow_real_read = (spec.is_local == true),
        allowed_real_read_roots = spec.allowed_real_read_roots,
    })

    local storeRoot = spec.store_root or ("/__gcpkg_sim__/" .. tostring(name) .. "/store")
    local store = M.new_virtual_store(vfs, storeRoot)
    local hw = util.deepcopy(spec.hardware or {
        nvidia_driver = facts.nvidia_driver or nil,
        cuda_devices = facts.cuda_devices or 0,
        vulkan_icd = facts.vulkan_icd or false,
        cpu_isa = facts.cpu_isa or ((rt.arch == "x86_64") and "avx2" or "neon"),
    })
    local pkgDb = M.new_virtual_pkg_db({
        manager = spec.pkg_manager or ((rt.os == "macos") and "brew" or (rt.os == "windows" and "winget" or "apt")),
        host_name = name,
        intents = intents,
        active_port_ref = activePortRef,
        initial_packages = spec.initial_packages or {},
    })

    -- Populate coherent virtual OS & C++ stdlib filesystem markers so real plugins inspecting
    -- VFS see consistent OS, C++ stdlib GLIBCXX/CXXABI symbols, and NVIDIA driver state!
    if rt.os == "linux" then
        vfs.write("/etc/os-release", "ID=" .. tostring(facts.distro or "ubuntu") .. "\nVERSION_ID=\"24.04\"\n")
        if rt.stdlib == "libstdc++" and rt.max_glibcxx then
            vfs.write("/usr/lib/x86_64-linux-gnu/libstdc++.so.6",
                "ELF_VIRTUAL_LIBSTDCXX GLIBCXX_" .. tostring(rt.max_glibcxx)
                .. " CXXABI_" .. tostring(rt.max_cxxabi or "1.3.15")
                .. ((rt.cxx11_abi == 1) and " _ZNSt7__cxx11" or " _ZNSs"))
        end
        if hw.nvidia_driver then
            vfs.write("/proc/driver/nvidia/version",
                "NVRM version: NVIDIA UNIX x86_64 Kernel Module  " .. tostring(hw.nvidia_driver) .. "  VirtualSim\n")
        end
    elseif rt.os == "windows" then
        vfs.write("C:/Windows/System32/ucrtbase.dll", "PE_VIRTUAL_UCRT " .. tostring(rt.ucrt_version or "10.0.22621"))
        vfs.write("C:/Windows/System32/msvcp140.dll", "PE_VIRTUAL_MSVC_STL " .. tostring(rt.crt_linkage or "MD"))
    elseif rt.os == "macos" then
        vfs.write("/usr/lib/libc++.1.dylib", "MACHO_VIRTUAL_LIBCXX _ZNSt3__1")
    end

    local host = {
        name = name,
        is_local = (spec.is_local == true),
        facts = facts,
        runtime = rt,
        hardware = hw,
        pkg_db = pkgDb,
        vfs = vfs,
        store = store,
        trace = trace,
        -- Network/health state (used for remote chaos simulation!)
        state = spec.state or "online",         -- "online" | "crashed" | "offline" | "partitioned"
        crash_after_ops = spec.crash_after_ops, -- optional integer: crash host mid-transfer!
        ops_count = 0,
    }

    function host:register_store_runtime(stdlibName, info)
        self.runtime.store_runtimes[stdlibName] = util.deepcopy(info or {})
    end

    function host:tick_op(opName)
        self.ops_count = self.ops_count + 1
        if self.state ~= "online" then
            error("E_REMOTE_TRANSPORT_FAILED: host '" .. tostring(self.name) .. "' is " .. tostring(self.state) .. " during " .. tostring(opName))
        end
        if self.crash_after_ops and self.ops_count >= self.crash_after_ops then
            self.state = "crashed"
            error("E_REMOTE_TRANSPORT_FAILED: host '" .. tostring(self.name) .. "' CRASHED mid-" .. tostring(opName) .. " (op #" .. tostring(self.ops_count) .. ")")
        end
    end

    -- Virtual process runner simulating compiler/tool/plugin-host invocations strictly via
    -- in-memory table lookup + structured intent recording (ZERO real OS processes!).
    -- Mirrors C++20 Process.cpp full-path executable enforcement: rejects bare names & `env -S`!
    local function validate_virtual_argv(argv)
        local cmd = tostring((type(argv) == "table" and argv[1]) or argv or "")
        local isAbs = (cmd:sub(1, 1) == "/") or (cmd:match("^[A-Za-z]:[/\\]") ~= nil)
        if not isAbs or cmd:find("*", 1, true) or cmd:find("?", 1, true) then
            if intents then
                intents:record(name, activePortRef and activePortRef.current or "", "proc.exec", cmd, { argv = argv }, "blocked_unregistered")
            end
            error("E_UNREGISTERED_EXECUTABLE: virtual exec requires exact full path (no bare command names/wildcards), got '" .. cmd .. "'")
        end
        if type(argv) == "table" and (cmd:match("/env$") or cmd:match("\\env%.exe$")) then
            for i = 2, #argv do
                local a = tostring(argv[i] or "")
                if a == "-S" or a:sub(1, 2) == "-S" or a == "--split-string" or a:sub(1, 15) == "--split-string=" then
                    if intents then
                        intents:record(name, activePortRef and activePortRef.current or "", "proc.exec", cmd, { argv = argv }, "blocked_unregistered")
                    end
                    error("E_UNREGISTERED_EXECUTABLE: virtual exec forbids env -S/--split-string bypass")
                end
            end
        end
        return cmd
    end

    local execHandler = nil
    local captureHandler = nil

    function host:set_exec_handler(fn) execHandler = fn end
    function host:set_capture_handler(fn) captureHandler = fn end

    function host:exec(argv, eOpts)
        eOpts = eOpts or {}
        local cmd = validate_virtual_argv(argv)
        self.trace[#self.trace + 1] = { host = self.name, op = "exec", argv = util.deepcopy(argv) }
        if eOpts.faults and eOpts.faults.plugin_crash and cmd:find("plugin%-host") then
            if intents then
                intents:record(self.name, activePortRef and activePortRef.current or "", "proc.exec", cmd, { argv = argv }, "blocked_fault")
            end
            error("E_PLUGIN_SUBPROCESS_CRASHED: simulated SIGSEGV in subprocess plugin host")
        end
        if execHandler then
            local code, errMsg = execHandler(argv, eOpts, self)
            if intents then
                intents:record(self.name, activePortRef and activePortRef.current or "", "proc.exec", cmd, { argv = argv, exit_code = code or 0 }, (code == nil or code == 0) and "ok" or "error")
            end
            if code and code ~= 0 then
                error(errMsg or ("virtual exec failed (exit " .. tostring(code) .. "): " .. cmd))
            end
            return 0
        end
        if intents then
            intents:record(self.name, activePortRef and activePortRef.current or "", "proc.exec", cmd, { argv = argv }, "ok")
        end
        return 0
    end

    function host:capture(argv, eOpts)
        eOpts = eOpts or {}
        local cmd = validate_virtual_argv(argv)
        self.trace[#self.trace + 1] = { host = self.name, op = "capture", argv = util.deepcopy(argv) }
        if captureHandler then
            local out, code = captureHandler(argv, eOpts, self)
            if intents then
                intents:record(self.name, activePortRef and activePortRef.current or "", "proc.capture", cmd, { argv = argv, exit_code = code or 0 }, (code == nil or code == 0) and "ok" or "error")
            end
            return tostring(out or ""), tonumber(code) or 0
        end
        if intents then
            intents:record(self.name, activePortRef and activePortRef.current or "", "proc.capture", cmd, { argv = argv }, "ok")
        end
        if cmd:find("nvidia%-smi") then
            if self.hardware.nvidia_driver then
                return tostring(self.hardware.nvidia_driver) .. "\n", 0
            end
            return "", 1
        end
        return "", 0
    end

    return host
end

-- ============================================================================
-- 6. VirtualWorld: Unified Local + Multi-Remote Environment Simulator
-- ============================================================================
function M.new_world(opts)
    opts = opts or {}
    local sharedTrace = {}
    local sharedIntents = M.new_intent_ledger()
    local activePortRef = { current = "" }
    local faults = util.deepcopy(opts.faults or {})
    local localFacts = util.deepcopy(opts.local_facts or opts.target_facts or { os = "linux", arch = "x86_64", libc = "glibc", stdlib = "libstdc++" })

    local localHost = M.new_virtual_host("local", {
        is_local = true,
        facts = localFacts,
        hardware = opts.local_hardware or { nvidia_driver = localFacts.nvidia_driver, cuda_devices = 0, vulkan_icd = false },
        initial_packages = opts.local_packages or {},
        trace = sharedTrace,
        intents = sharedIntents,
        active_port_ref = activePortRef,
        allowed_real_read_roots = opts.allowed_real_read_roots,
    })

    local remotes = {}
    local defaultRemotes = opts.remotes or {
        -- Remote 1: Production server with OLDER glibc 2.31 + GLIBCXX_3.4.28 (tests C++ stdlib ABI drift!)
        ["remote-prod-glibc231"] = {
            facts = { os = "linux", arch = "x86_64", libc = "glibc", max_glibc = "2.31", stdlib = "libstdc++", max_glibcxx = "3.4.28", max_cxxabi = "1.3.12", cxx11_abi = 1 },
            hardware = { nvidia_driver = nil, cuda_devices = 0, vulkan_icd = false },
        },
        -- Remote 2: GPU compute node with NVIDIA driver 550.54.14 + modern glibc 2.38 (Boundary #24!)
        ["remote-gpu-cuda"] = {
            facts = { os = "linux", arch = "x86_64", libc = "glibc", max_glibc = "2.38", stdlib = "libstdc++", max_glibcxx = "3.4.32", max_cxxabi = "1.3.15", cxx11_abi = 1 },
            hardware = { nvidia_driver = "550.54.14", cuda_devices = 2, vulkan_icd = true },
        },
        -- Remote 3: Minimal musl + libc++ container edge node (tests libc/stdlib mismatch vs store libc++!)
        ["remote-edge-musl"] = {
            facts = { os = "linux", arch = "x86_64", libc = "musl", musl_version = "1.2.4", stdlib = "libc++", libcxx_abi_version = 1 },
            hardware = { nvidia_driver = nil, cuda_devices = 0, vulkan_icd = false },
        },
    }

    for rName, rSpec in pairs(defaultRemotes) do
        local s = util.deepcopy(rSpec)
        s.is_local = false
        s.trace = sharedTrace
        s.intents = sharedIntents
        s.active_port_ref = activePortRef
        if faults.remote_crash then
            s.crash_after_ops = s.crash_after_ops or 2
        elseif faults.network_down then
            s.state = "offline"
        end
        remotes[rName] = M.new_virtual_host(rName, s)
    end

    local world = {
        local_host = localHost,
        remotes = remotes,
        faults = faults,
        trace = sharedTrace,
        intents = sharedIntents,
        active_port_ref = activePortRef,
        source_table = util.deepcopy(opts.source_table or {}),
        network = {
            online = not (faults.network_down == true or faults.offline == true),
            registry_reachable = not (faults.network_down == true),
        },
    }

    function world:set_active_port(portId)
        self.active_port_ref.current = tostring(portId or "")
    end

    -- Port-scoped Intent Recorder (`ctx.intent`): degrades EVERY external interaction into
    -- (1) in-memory table lookup in `world` + (2) immutable structured intent recording!
    function world:port_intent_api(portId)
        local pid = tostring(portId or "")
        local api = {}
        function api.record(kind, target, detail, outcome)
            return self.intents:record("local", pid, kind, target, detail, outcome or "ok")
        end
        function api.exec(argv, eOpts)
            self:set_active_port(pid)
            return self.local_host:exec(argv, util.merge({ faults = self.faults }, eOpts or {}))
        end
        function api.fetch(url, sha256, fOpts)
            self:set_active_port(pid)
            return self:fetch_source(url, sha256, fOpts)
        end
        function api.host_pkg(op, pkg, detail)
            self:set_active_port(pid)
            return self.intents:record("local", pid, "host.pkg_" .. tostring(op), tostring(pkg), detail or {}, "ok")
        end
        function api.probe(subject, detail)
            return self.intents:record("local", pid, "host.probe", tostring(subject), detail or {}, "ok")
        end
        function api.remote(remoteName, op, detail)
            return self.intents:record(tostring(remoteName), pid, "remote." .. tostring(op), tostring(remoteName), detail or {}, "ok")
        end
        function api.abi(abiSpec)
            return self.intents:record("local", pid, "abi.declare", tostring(abiSpec and abiSpec.stdlib or abiSpec and abiSpec.libc or "abi"), abiSpec or {}, "ok")
        end
        function api.list() return self.intents:for_port(pid) end
        function api.digest() return self.intents:digest(pid) end
        function api.summary() return self.intents:summary() end
        return api
    end

    function world:remote(name)
        return self.remotes[name]
    end

    function world:add_remote(name, spec)
        local s = util.deepcopy(spec or {})
        s.is_local = false
        s.trace = self.trace
        s.intents = self.intents
        s.active_port_ref = self.active_port_ref
        self.remotes[name] = M.new_virtual_host(name, s)
        return self.remotes[name]
    end

    -- Simulated HTTP/Registry source fetch: pure in-memory table lookup (`source_table` + `network`) + intent recording!
    function world:fetch_source(url, sha256, fOpts)
        fOpts = fOpts or {}
        local u = tostring(url)
        local cachedEntry = self.source_table[u]
        local isCached = (fOpts.cached == true) or (cachedEntry ~= nil)
        self.trace[#self.trace + 1] = { host = "network", op = "http.fetch", url = u, sha256 = sha256 }
        if not self.network.online and not isCached then
            self.intents:record("network", self.active_port_ref.current, "net.fetch", u, { sha256 = sha256, cached = false }, "blocked_fault")
            error("E_NETWORK_UNAVAILABLE: virtual network is down while fetching " .. u)
        end
        local dig = sha256 or (cachedEntry and cachedEntry.sha256) or util.sha256(u)
        self.intents:record("network", self.active_port_ref.current, "net.fetch", u, { sha256 = dig, from_cache = isCached }, isCached and "cache_hit" or "ok")
        return { url = u, sha256 = dig, from_cache = isCached }
    end

    -- Simulated leaf-first cross-host deploy (`local_host` -> `remoteName`) with atomic incoming tx,
    -- mid-transfer crash safety verification, AND remote C++ stdlib / libc / GPU ABI check!
    function world:deploy_closure(remoteName, orderedKeys, dOpts)
        dOpts = dOpts or {}
        local dst = assert(self.remotes[remoteName], "unknown virtual remote '" .. tostring(remoteName) .. "'")
        local src = self.local_host
        local txId = dOpts.tx_id or ("sim-deploy-" .. tostring(remoteName))

        if not self.network.online then
            error("E_REMOTE_TRANSPORT_FAILED: network offline; cannot deploy to '" .. tostring(remoteName) .. "'")
        end

        local deployed = {}
        local abiIssues = {}
        for _, key in ipairs(orderedKeys or {}) do
            local m = src.store.manifests[key]
            if m and m.scope ~= "system" and m.portable ~= false then
                dst:tick_op("ssh_stream_pkg:" .. tostring(key))
                local incomingDir = dst.store.root .. "/.gcpkg/incoming/" .. txId .. "/" .. tostring(key)
                dst.vfs.mkdirs(incomingDir)
                -- Copy virtual files from local store pkg -> remote incoming stage
                local srcPkg = src.store:pkg_dir(key)
                for _, rel in ipairs(src.vfs.walk_files(srcPkg)) do
                    local data = src.vfs.read(srcPkg .. "/" .. rel)
                    dst.vfs.write(incomingDir .. "/" .. rel, data)
                end

                -- Re-check C++ stdlib / libc / GPU ABI on target remote host!
                if m.abi_requirements then
                    local okAbi, diags = M.check_host_abi_compat(m.abi_requirements, dst)
                    if not okAbi then
                        for _, d in ipairs(diags) do abiIssues[#abiIssues + 1] = d end
                    end
                end

                dst:tick_op("ssh_atomic_commit:" .. tostring(key))
                local committed = dst.store:commit_staged(txId, key, incomingDir, m, { faults = self.faults })
                -- If this deployed artifact provides a C++ runtime (e.g. store libc++ or libstdc++),
                -- register it on the remote host's store runtime state!
                if m.provides_stdlib then
                    dst:register_store_runtime(m.provides_stdlib.name, m.provides_stdlib)
                end
                deployed[#deployed + 1] = committed.key
            end
        end

        return {
            remote = remoteName,
            deployed_keys = deployed,
            abi_compatible = (#abiIssues == 0),
            abi_diagnostics = abiIssues,
        }
    end

    return world
end

return M
