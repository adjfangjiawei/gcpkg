-- gcpkg.sim_env -- Pure Microkernel Virtual Local & Remote Environment Simulator.
--
-- Microkernel purity invariant (Red Line 1):
--   ZERO hardcoded OS, architecture, libc, stdlib, compiler, package-manager,
--   or hardware/accelerator domain knowledge! All domain presets, virtual host
--   seeds, domain remotes, and ABI/closure verifiers are injected dynamically by
--   installed domain plugins via generic microkernel hooks.
--
-- Provides a coherent, deterministic, zero-real-side-effect virtual substrate:
--   0. IntentLedger      : Immutable, canonically hashable & diffable intent log.
--   1. VirtualFS         : Per-host in-memory filesystem overlay (files, dirs, symlinks,
--                          permissions, walk_files, atomic rename).
--   2. Pluggable ABI     : Generic declarative & hook-dispatched host/closure verifier.
--   3. VirtualPkgDB      : Stateful generic virtual host package manager with rdepends,
--                          drift, and Boundary #79 protection checks.
--   4. VirtualStore      : In-memory Store with two-phase atomic commit, power-loss crash
--                          injection & orphan recovery, live leases, and tamper detection.
--   5. VirtualHost       : Simulated local or remote machine (VFS, Store, PkgDB, Runtime,
--                          Hardware, pluggable virtual exec/capture handlers).
--   6. VirtualWorld      : Multi-host local + remote transport simulator with leaf-first
--                          atomic deploy, mid-transfer crash & network outage simulation.
local util = require("gcpkg.util")
local fs_real = require("gcpkg.fs")
local version = require("gcpkg.version")
local safety = require("gcpkg.safety")
local M = {}

local norm_path = util.norm_path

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

    local function can_real_read(p)
        if not fallbackRead then return false end
        local np = norm_path(p)
        local low = np:lower()
        -- Pure in-memory virtual simulator namespace NEVER touches real host filesystem!
        if low == "/__gcpkg_sim__" or low:sub(1, 15) == "/__gcpkg_sim__/" then
            return false
        end
        if safety.is_forbidden_host_dir_lexical(np)
           or safety.is_forbidden_sensitive_path(np)
           or safety.is_protected_system_path(np)
           or safety.is_host_system_path(np) then
            return false
        end
        if #allowedReadRoots > 0 then
            for _, rr in ipairs(allowedReadRoots) do
                if np == rr or np:sub(1, #rr + 1) == (rr .. "/") then
                    return true
                end
            end
            return false
        end
        -- Fail closed when neither explicit allowedReadRoots nor OS safety policies are configured.
        return safety.has_policies()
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

    function vfs.mtime(p)
        local np = norm_path(p)
        if files[np] ~= nil then return files[np].mtime or 0 end
        if dirs[np] == true then return 0 end
        if can_real_read(p) and fs_real.mtime then return fs_real.mtime(p) or 0 end
        return 0
    end

    function vfs.is_executable(p)
        local np = norm_path(p)
        if files[np] ~= nil then
            local m = tonumber(files[np].mode) or 420
            return (m & 0x49) ~= 0
        end
        if can_real_read(p) and fs_real.is_executable then return fs_real.is_executable(p) end
        return false
    end

    function vfs.lstat(p)
        local np = norm_path(p)
        if files[np] ~= nil then
            local e = files[np]
            return {
                type = (e.symlink ~= nil) and "symlink" or "file",
                size = #(e.content or ""),
                mtime = e.mtime or 0,
                mode = e.mode or 420,
                executable = ((tonumber(e.mode) or 420) & 0x49) ~= 0,
            }
        end
        if dirs[np] == true then
            return { type = "dir", size = 0, mtime = 0, mode = 493, executable = true }
        end
        if can_real_read(p) and fs_real.lstat then return fs_real.lstat(p) end
        return nil
    end

    function vfs.lines(p)
        local data = vfs.read(p)
        if type(data) ~= "string" then return {} end
        return util.lines(data)
    end

    function vfs.cwd()
        return "/__gcpkg_sim__"
    end

    function vfs.sha256_file(p)
        local data = vfs.read(p)
        if type(data) ~= "string" then return nil end
        return util.sha256(data)
    end

    function vfs.sha256_files(root, relPaths)
        local nr = norm_path(root)
        local out = {}
        for _, rel in ipairs(relPaths or {}) do
            local h = vfs.sha256_file(nr .. "/" .. tostring(rel))
            if h then out[rel] = h end
        end
        return out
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
        files[np] = { content = tostring(data or ""), mode = mode or 420, mtime = #trace + 1 }
        rec("fs.write", np, #files[np].content)
        return true
    end

    function vfs.append(p, data)
        local np = norm_path(p)
        ensure_parents(np)
        local prev = (files[np] and files[np].content) or (can_real_read(p) and fs_real.read(p)) or ""
        files[np] = { content = prev .. tostring(data or ""), mode = (files[np] and files[np].mode) or 420, mtime = #trace + 1 }
        rec("fs.append", np, #tostring(data or ""))
        return true
    end

    function vfs.copy_files(srcRoot, dstRoot, relPaths)
        local ns, nd = norm_path(srcRoot), norm_path(dstRoot)
        for _, rel in ipairs(relPaths or {}) do
            vfs.copy(ns .. "/" .. tostring(rel), nd .. "/" .. tostring(rel))
        end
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
-- 2. Generic Pluggable Runtime State & Compatibility Engine (Domain-Pure!)
-- ============================================================================
local function build_runtime_state(facts)
    local rt = util.deepcopy(facts or {})
    -- Store-installed runtime capabilities populated when runtime artifacts commit
    -- into this host's virtual store (domain plugins define schema & semantics).
    rt.store_runtimes = {}
    return rt
end

-- Check whether an artifact's declared compatibility requirements are satisfied on `targetHost`.
-- 100% domain-pure: evaluates generic declarative constraints (`require_eq`, `require_min_version`,
-- `require_present`) PLUS any domain-specific verifier callbacks supplied by active plugins.
-- Returns `ok, diagnostics` (each diag has `{ code, message }`).
function M.check_host_abi_compat(artAbi, targetHost, checkers)
    local diags = {}
    if type(artAbi) ~= "table" or not targetHost then return true, diags end
    local rt = targetHost.runtime or {}
    local hw = targetHost.hardware or {}

    local function append_diags(list)
        if type(list) ~= "table" then return end
        for _, d in ipairs(list) do
            if type(d) == "table" and d.code then
                diags[#diags + 1] = d
            elseif type(d) == "string" then
                diags[#diags + 1] = { code = d:match("(E_[A-Z0-9_]+)") or "E_ABI_INCOMPATIBLE", message = d }
            end
        end
    end

    -- 1. Generic declarative equality rules: `{ key, value, store_runtime?, code?, message? }`
    for _, rule in ipairs(artAbi.require_eq or {}) do
        if type(rule) == "table" and rule.key ~= nil then
            local sr = rule.store_runtime and rt.store_runtimes and rt.store_runtimes[rule.store_runtime]
            local actual = (sr and sr[rule.key] ~= nil) and sr[rule.key] or rt[rule.key]
            if actual ~= nil and tostring(actual) ~= tostring(rule.value) then
                diags[#diags + 1] = {
                    code = rule.code or "E_ABI_INCOMPATIBLE",
                    message = rule.message or ("artifact requires " .. tostring(rule.key) .. "=" .. tostring(rule.value)
                        .. " != host '" .. tostring(targetHost.name) .. "' " .. tostring(actual)),
                }
            end
        end
    end

    -- 2. Generic declarative minimum-version rules: `{ min, host_key, store_runtime?, store_key?, target?, code?, message? }`
    for _, rule in ipairs(artAbi.require_min_version or {}) do
        if type(rule) == "table" and rule.min ~= nil and rule.host_key ~= nil then
            local sr = rule.store_runtime and rt.store_runtimes and rt.store_runtimes[rule.store_runtime]
            local container = (rule.target == "hardware") and hw or rt
            local actual = (sr and sr[rule.store_key or rule.host_key]) or container[rule.host_key]
            if actual ~= nil and version.compare(tostring(rule.min), tostring(actual)) > 0 then
                diags[#diags + 1] = {
                    code = rule.code or "E_ABI_VERSION_TOO_OLD",
                    message = rule.message or ("artifact requires " .. tostring(rule.host_key) .. " >= " .. tostring(rule.min)
                        .. " > host '" .. tostring(targetHost.name) .. "' " .. tostring(actual)),
                }
            end
        end
    end

    -- 3. Generic declarative presence rules: `{ key, target = "hardware"|"runtime", store_runtime?, code?, message? }`
    for _, rule in ipairs(artAbi.require_present or {}) do
        if type(rule) == "table" and rule.key ~= nil then
            local sr = rule.store_runtime and rt.store_runtimes and rt.store_runtimes[rule.store_runtime]
            local container = (rule.target == "hardware") and hw or rt
            local present = (sr ~= nil) or (container[rule.key] ~= nil and container[rule.key] ~= false)
            if not present then
                diags[#diags + 1] = {
                    code = rule.code or "E_ABI_REQUIREMENT_MISSING",
                    message = rule.message or ("artifact requires '" .. tostring(rule.key)
                        .. "' absent on host '" .. tostring(targetHost.name) .. "'"),
                }
            end
        end
    end

    -- 4. Plugin-supplied domain ABI verifiers
    local allCheckers = {}
    for _, fn in ipairs(checkers or {}) do allCheckers[#allCheckers + 1] = fn end
    for _, fn in ipairs(targetHost.abi_checkers or {}) do allCheckers[#allCheckers + 1] = fn end
    for _, fn in ipairs(allCheckers) do
        if type(fn) == "function" then
            append_diags(fn(artAbi, targetHost))
        end
    end

    return (#diags == 0), diags
end

-- Check closure-wide compatibility consistency across all formally installed artifacts.
-- 100% domain-pure: checks generic `unique_axes` declarations + plugin-supplied closure verifiers.
function M.check_closure_consistency(abiList, checkers)
    local diags = {}
    local seenAxis = {}
    for _, item in ipairs(abiList or {}) do
        local a = (type(item) == "table" and item.abi) or item
        if type(a) == "table" and type(a.unique_axes) == "table" then
            for axisKey, spec in pairs(a.unique_axes) do
                local val = type(spec) == "table" and spec.value or spec
                local code = (type(spec) == "table" and spec.code) or "E_ABI_CLOSURE_CONFLICT"
                if val ~= nil then
                    if seenAxis[axisKey] ~= nil and tostring(seenAxis[axisKey]) ~= tostring(val) then
                        diags[#diags + 1] = {
                            code = code,
                            message = "closure mixes incompatible axis '" .. tostring(axisKey) .. "': '"
                                .. tostring(seenAxis[axisKey]) .. "' vs '" .. tostring(val)
                                .. "' (" .. tostring(type(item) == "table" and item.port_id or "?") .. ")",
                        }
                    else
                        seenAxis[axisKey] = val
                    end
                end
            end
        end
    end
    for _, fn in ipairs(checkers or {}) do
        if type(fn) == "function" then
            local extra = fn(abiList or {})
            if type(extra) == "table" then
                for _, d in ipairs(extra) do
                    if type(d) == "table" and d.code then
                        diags[#diags + 1] = d
                    elseif type(d) == "string" then
                        diags[#diags + 1] = { code = d:match("(E_[A-Z0-9_]+)") or "E_ABI_CLOSURE_CONFLICT", message = d }
                    end
                end
            end
        end
    end
    return (#diags == 0), diags
end

-- ============================================================================
-- 3. Virtual Host Package Manager with Boundary #79 State
-- ============================================================================
function M.new_virtual_pkg_db(opts)
    opts = opts or {}
    local db = {
        manager = opts.manager or "pkg-sim",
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
            error("E_HOST_MUTATION_FORBIDDEN: host package '" .. tostring(pkg) .. "' missing; requires --allow-host-install")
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

    function st:release_lease(outputKey, leaseId)
        if leaseId == nil then
            -- Single-arg form: release matching leaseId across all keys
            local targetId = outputKey
            for k, bucket in pairs(self.leases) do
                if type(bucket) == "table" then
                    bucket[targetId] = nil
                    if next(bucket) == nil then self.leases[k] = nil end
                end
            end
            return
        end
        if type(self.leases[outputKey]) == "table" then
            self.leases[outputKey][leaseId] = nil
            if next(self.leases[outputKey]) == nil then self.leases[outputKey] = nil end
        end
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
    local hw = util.deepcopy(spec.hardware or {})
    local pkgDb = M.new_virtual_pkg_db({
        manager = spec.pkg_manager or facts.pkg_manager or "pkg-sim",
        host_name = name,
        intents = intents,
        active_port_ref = activePortRef,
        initial_packages = spec.initial_packages or {},
    })

    -- Apply any plugin/caller-supplied virtual seed files (ZERO hardcoded OS/runtime paths in microkernel!).
    if type(spec.seed_files) == "table" then
        for _, path in ipairs(util.keys(spec.seed_files)) do
            vfs.write(path, tostring(spec.seed_files[path] or ""))
        end
    end

    local host = {
        name = name,
        is_local = (spec.is_local == true),
        scheme = spec.scheme,
        allow_rpc_root = (spec.allow_rpc_root == true),
        facts = facts,
        runtime = rt,
        hardware = hw,
        pkg_db = pkgDb,
        vfs = vfs,
        store = store,
        trace = trace,
        abi_checkers = util.deepcopy(spec.abi_checkers or {}),
        -- Network/health state (used for remote chaos simulation!)
        state = spec.state or "online",         -- "online" | "crashed" | "offline" | "partitioned"
        crash_after_ops = spec.crash_after_ops, -- optional integer: crash host mid-transfer!
        ops_count = 0,
    }

    function host:register_store_runtime(runtimeName, info)
        self.runtime.store_runtimes[tostring(runtimeName)] = util.deepcopy(info or {})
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
        if type(argv) == "table" and safety.prog_basename(cmd) == "env" then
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
    local localFacts = util.deepcopy(opts.local_facts or opts.target_facts or {})

    local localHost = M.new_virtual_host("local", {
        is_local = true,
        facts = localFacts,
        hardware = util.deepcopy(opts.local_hardware or {}),
        seed_files = opts.local_seed_files,
        initial_packages = opts.local_packages or {},
        trace = sharedTrace,
        intents = sharedIntents,
        active_port_ref = activePortRef,
        allowed_real_read_roots = opts.allowed_real_read_roots,
    })

    local remotes = {}
    -- Domain-pure default remote: mirrors local facts unless caller/plugins register specialized remotes.
    local defaultRemotes = opts.remotes or {
        ["remote-sim-1"] = {
            facts = util.deepcopy(localFacts),
            hardware = util.deepcopy(opts.remote_hardware or {}),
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
        abi_checkers = {},
        closure_checkers = {},
        fault_handlers = {},
        source_table = util.deepcopy(opts.source_table or {}),
        network = {
            online = not (faults.network_down == true or faults.offline == true),
            registry_reachable = not (faults.network_down == true),
        },
    }

    function world:register_abi_checker(fn)
        if type(fn) == "function" then self.abi_checkers[#self.abi_checkers + 1] = fn end
    end

    function world:register_closure_checker(fn)
        if type(fn) == "function" then self.closure_checkers[#self.closure_checkers + 1] = fn end
    end

    function world:register_fault_handler(faultName, fn)
        if type(faultName) == "string" and type(fn) == "function" then
            self.fault_handlers[faultName] = fn
        end
    end

    function world:first_remote_name()
        local ks = util.keys(self.remotes)
        return ks[1]
    end

    function world:first_remote()
        local k = self:first_remote_name()
        return k and self.remotes[k] or nil
    end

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
            return self.intents:record("local", pid, "abi.declare", tostring(abiSpec and (abiSpec.axis or abiSpec.id) or "abi"), abiSpec or {}, "ok")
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
        if self.faults.remote_crash and not s.crash_after_ops then
            s.crash_after_ops = 2
        elseif self.faults.network_down and not s.state then
            s.state = "offline"
        end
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

    -- Simulated leaf-first cross-host deploy (`local_host` -> `remoteName`) with full local-parity
    -- remote store path validation, symlink escape audit, lease & digest conflict protection,
    -- local-store path leak audit, mid-transfer crash safety, and pluggable remote ABI verification!
    function world:deploy_closure(remoteName, orderedKeys, dOpts)
        dOpts = dOpts or {}
        local dst = assert(self.remotes[remoteName], "unknown virtual remote '" .. tostring(remoteName) .. "'")
        local src = self.local_host
        local txId = dOpts.tx_id or ("sim-deploy-" .. tostring(remoteName))

        -- Enforce identical local store-path safety protections on remote store targets!
        safety.validate_remote_store_path(dst.store.root, { allow_rpc_root = dst.allow_rpc_root == true })

        if not self.network.online then
            error("E_REMOTE_TRANSPORT_FAILED: network offline; cannot deploy to '" .. tostring(remoteName) .. "'")
        end
        dst:tick_op("remote_handshake")

        local deployed = {}
        local abiIssues = {}
        for _, key in ipairs(orderedKeys or {}) do
            local m = src.store.manifests[key]
            if m and (m.scope == "system" or m.portable == false) then
                if dOpts.strict_portable == true and not util.startswith(tostring(m.name or ""), "sys-ports/") then
                    error("E_NON_PORTABLE_SYSTEM_DEP: refusing to deploy non-portable system artifact '"
                        .. tostring(m.name or key) .. "' to remote '" .. tostring(remoteName) .. "'")
                end
            elseif m and m.scope ~= "system" and m.portable ~= false then
                local remHeld = dst.store.leases[key]
                if remHeld and next(remHeld) ~= nil and dOpts.overwrite_leased ~= true then
                    error("E_PORT_IN_USE: remote '" .. tostring(remoteName) .. "' holds active lease on '" .. tostring(key) .. "'")
                end
                dst:tick_op("remote_stream_pkg:" .. tostring(key))
                local incomingDir = dst.store.root .. "/.gcpkg/incoming/" .. txId .. "/" .. tostring(key)
                dst.vfs.mkdirs(incomingDir)
                -- Copy virtual files from local store pkg -> remote incoming stage with symlink & path-leak audits
                local srcPkg = src.store:pkg_dir(key)
                for _, rel in ipairs(src.vfs.walk_files(srcPkg)) do
                    local srcFile = srcPkg .. "/" .. rel
                    if src.vfs.is_symlink(srcFile) then
                        local linkTarget = src.vfs.readlink(srcFile) or ""
                        local resolvedTarget = src.vfs.realpath(srcFile)
                        if not util.is_within(resolvedTarget, srcPkg, false) then
                            error("E_SANDBOX_VIOLATION: remote deploy blocked symlink escape '"
                                .. tostring(rel) .. "' -> '" .. tostring(linkTarget) .. "'")
                        end
                        dst.vfs.symlink(linkTarget, incomingDir .. "/" .. rel)
                    else
                        local data = src.vfs.read(srcFile)
                        if type(data) == "string" and src.store.root ~= "" and dst.store.root ~= src.store.root
                            and data:find(src.store.root, 1, true) then
                            error("E_STAGING_PATH_LEAK: unrelocated local store path '" .. tostring(src.store.root)
                                .. "' leaked into remote artifact '" .. tostring(key) .. "/" .. tostring(rel) .. "'")
                        end
                        dst.vfs.write(incomingDir .. "/" .. rel, data)
                    end
                end

                -- Re-check artifact ABI constraints on target remote host via generic + plugin checkers!
                if m.abi_requirements then
                    local okAbi, diags = M.check_host_abi_compat(m.abi_requirements, dst, self.abi_checkers)
                    if not okAbi then
                        for _, d in ipairs(diags) do abiIssues[#abiIssues + 1] = d end
                    end
                end

                dst:tick_op("remote_atomic_commit:" .. tostring(key))
                local committed = dst.store:commit_staged(txId, key, incomingDir, m, { faults = self.faults })
                if m.provides_runtime then
                    dst:register_store_runtime(m.provides_runtime.name, m.provides_runtime)
                end
                deployed[#deployed + 1] = committed.key
            end
        end
        dst:tick_op("remote_sync_finalize")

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
