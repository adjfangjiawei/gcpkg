-- gcpkg.bus -- Installed-Only Activation & Per-Port Isolated Dependency Scopes.
--
-- Microkernel Red Lines enforced:
--   - Red Line 2 (Installed-Only Activation): ZERO `activate_roots()`, ZERO loading
--     of uninstalled `plugin.lua` from source trees. Every active plugin comes
--     strictly from `<store>/manifest/*.json` + `<store>/pkg/<key>/`.
--   - Red Line 3 (Dependency-Scoped Visibility): Each port/plugin receives its own
--     isolated `Scope` built strictly from its declared installed dependency closure.
--     Undeclared plugin/capability access fails with `E_UNDECLARED_PLUGIN_DEPENDENCY`.
--   - Boundary #2 / #37: Validates recursive `runtime_deps` integrity before activating
--     any installed plugin (`E_BROKEN_PLUGIN_DEPENDENCY`); top-level CLI commands and
--     `@store:<scheme>` providers respect `<store>/.gcpkg/store-active.yaml` slot pinning.
--   - Boundary #69: Every `plugin.lua` executes inside a fresh sealed `_ENV` (`gcpkg.sys`
--     is NEVER visible to plugins!).
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local store = require("gcpkg.store")
local config = require("gcpkg.config")
local features = require("gcpkg.features")
local sandbox = require("gcpkg.sandbox")
local safety = require("gcpkg.safety")
local exec = require("gcpkg.exec")
local paths = require("gcpkg.paths")
local log = require("gcpkg.log")
local M = {}

-------------------------------------------------------------------------------
-- Helpers: manifest integrity & closure computation
-------------------------------------------------------------------------------
local _pluginEntryCache = {}
local _sharedCanonRootCache = {}
local _verifiedPrefixCache = {}
local _storeTmpMade = {}
M._shared_canon_cache = _sharedCanonRootCache

local function manifest_plugin_entry(m)
    if not m or type(m) ~= "table" then return nil end
    local rel = m.plugin_entry
    if type(rel) ~= "string" or rel == "" then return nil end
    local prefix = m.prefix or ""
    if prefix == "" then return nil end
    local sig = tostring(m.key or "") .. "|" .. tostring(m.manifest_digest or m.content_digest or "") .. "|" .. prefix .. "|" .. rel
    local cached = _pluginEntryCache[sig]
    if cached ~= nil then
        return cached ~= false and cached or nil
    end
    local full = util.isabs(rel) and util.join(rel) or util.join(prefix, rel)
    -- Red Line 2: a plugin.lua may ONLY activate from inside its installed `<store>/pkg/<key>/` prefix!
    if not paths.is_inside(full, prefix) then
        _pluginEntryCache[sig] = false
        return nil
    end
    if fs.isfile(full) then
        _pluginEntryCache[sig] = full
        return full
    end
    _pluginEntryCache[sig] = false
    return nil
end

local function extract_dep_key(v)
    if type(v) == "table" then return v.output_key or v.key or v.manifest_key end
    return tostring(v or "")
end

local function manifest_dep_keys(m, includeBuild, includeConsume)
    local out = {}
    local seen = {}
    local function add(list)
        if type(list) ~= "table" then return end
        for _, v in ipairs(list) do
            local k = extract_dep_key(v)
            if k and k ~= "" and not seen[k] then
                seen[k] = true
                out[#out + 1] = k
            end
        end
    end
    add(m.runtime_deps)
    if includeConsume then
        add(m.consume_deps)
    end
    if includeBuild then
        add(m.build_deps)
    end
    return out
end

-- Recursively verify that every `runtime_deps` entry in `manifest` is committed, present on disk,
-- and satisfies its `ImmutableOutputRef` (`expected_content_digest` / `expected_manifest_digest`).
function M.verify_runtime_closure(allManifests, rootKey, visited)
    visited = visited or {}
    if visited[rootKey] then return true end
    visited[rootKey] = true
    local m = allManifests[rootKey]
    if not m then
        return false, "missing manifest for dependency key '" .. tostring(rootKey) .. "'"
    end
    if m.install_state == "retired" or m.status == "retired" then
        return false, "artifact '" .. tostring(rootKey) .. "' is retired and cannot be activated"
    end
    if m.prefix and m.prefix ~= "" then
        local pSig = tostring(rootKey) .. "|" .. tostring(m.manifest_digest or m.content_digest or "") .. "|" .. m.prefix
        if not _verifiedPrefixCache[pSig] then
            if not fs.isdir(m.prefix) then
                return false, "installed prefix directory missing for '" .. tostring(rootKey) .. "': " .. tostring(m.prefix)
            end
            if m.manifest_digest or m.content_digest then
                _verifiedPrefixCache[pSig] = true
            end
        end
    end
    -- Verify ImmutableOutputRef commitments on `runtime_dep_refs` (supports both array and key-map formats).
    for kHint, ref in pairs(m.runtime_dep_refs or {}) do
        if type(ref) == "table" then
            local refKey = ref.output_key or (type(kHint) == "string" and kHint or nil)
            if refKey then
                local dm = allManifests[refKey]
                if not dm then
                    return false, "missing referenced output '" .. tostring(refKey) .. "'"
                end
                local expContent = ref.expected_content_digest or ref.content_digest
                local expManifest = ref.expected_manifest_digest or ref.manifest_digest
                if expContent and expContent ~= "" and dm.content_digest ~= expContent then
                    return false, "E_ARTIFACT_CONTENT_CONFLICT: '" .. tostring(refKey) .. "' content_digest mismatch"
                end
                if expManifest and expManifest ~= "" and dm.manifest_digest ~= expManifest then
                    return false, "E_ARTIFACT_CONTENT_CONFLICT: '" .. tostring(refKey) .. "' manifest_digest mismatch"
                end
            end
        end
    end
    for _, depKey in ipairs(manifest_dep_keys(m, false, false)) do
        local ok, err = M.verify_runtime_closure(allManifests, depKey, visited)
        if not ok then
            return false, tostring(m.name or rootKey) .. " -> " .. tostring(err)
        end
    end
    return true
end

-- Collect topological order of keys in `closureKeys` (dependencies before dependents).
local function topo_sort_keys(allManifests, closureKeys)
    local inSet = {}
    for _, k in ipairs(closureKeys or {}) do inSet[k] = true end
    local visited, visiting, order = {}, {}, {}

    local function dfs(k)
        if visited[k] or not inSet[k] then return end
        if visiting[k] then return end
        visiting[k] = true
        local m = allManifests[k]
        if m then
            for _, dk in ipairs(manifest_dep_keys(m, false)) do
                if inSet[dk] then dfs(dk) end
            end
        end
        visiting[k] = nil
        visited[k] = true
        order[#order + 1] = k
    end

    local sortedInput = util.sorted_list(closureKeys or {})
    for _, k in ipairs(sortedInput) do dfs(k) end
    return order
end

-- Expand `seedKeys` with their transitive `runtime_deps` (InstallationClosure).
function M.expand_closure(allManifests, seedKeys)
    local seen = {}
    local list = {}
    local function visit(k)
        if seen[k] or not allManifests[k] then return end
        seen[k] = true
        local m = allManifests[k]
        for _, dk in ipairs(manifest_dep_keys(m, false)) do
            visit(dk)
        end
        list[#list + 1] = k
    end
    for _, k in ipairs(seedKeys or {}) do
        visit(k)
    end
    return list
end

-- Extract ONLY dependency keys that manifest `m` explicitly re-exports with `visibility: "public"`.
local function manifest_public_dep_keys(m)
    local out = {}
    local seen = {}
    local function add_key(k)
        if type(k) == "string" and k ~= "" and not seen[k] then
            seen[k] = true
            out[#out + 1] = k
        end
    end
    local function scan_list(list)
        if type(list) == "table" then
            for _, v in ipairs(list) do add_key(extract_dep_key(v)) end
        end
    end
    scan_list(m.public_deps)
    scan_list(m.public_runtime_deps)
    scan_list(m.public_consume_deps)
    local function scan_refs(refList)
        if type(refList) == "table" then
            for kHint, ref in pairs(refList) do
                if type(ref) == "table" and ref.visibility == "public" then
                    local ek = extract_dep_key(ref)
                    add_key((ek and ek ~= "") and ek or (type(kHint) == "string" and kHint or ""))
                end
            end
        end
    end
    scan_refs(m.runtime_dep_refs)
    scan_refs(m.consume_dep_refs)
    scan_refs(m.dep_edges)
    return out
end

-- Expand `seedKeys` strictly along explicit `visibility: "public"` re-export edges (VisibilityClosure).
-- Invariant: `VisibilityClosure(seeds) ⊆ InstallationClosure(seeds)` (Red Line 3 / AC-013).
function M.expand_visibility_closure(allManifests, seedKeys)
    local seen = {}
    local list = {}
    local function visit(k)
        if seen[k] or not allManifests[k] then return end
        seen[k] = true
        local m = allManifests[k]
        for _, dk in ipairs(manifest_public_dep_keys(m)) do
            visit(dk)
        end
        list[#list + 1] = k
    end
    for _, k in ipairs(seedKeys or {}) do
        visit(k)
    end
    return list
end

local _binDirCache = {}

-- Collect bin directories from a set of manifests for strict `clean_env` PATH.
function M.collect_bin_dirs(allManifests, closureKeys)
    local dirs = {}
    local seen = {}
    for _, k in ipairs(closureKeys or {}) do
        local m = allManifests[k]
        if m then
            local mSig = tostring(m.manifest_digest or m.content_digest or m.tree_digest or m.prefix or "")
            local cached = _binDirCache[k]
            local mDirs
            if cached and cached.sig == mSig then
                mDirs = cached.dirs
            else
                mDirs = {}
                local mSeen = {}
                if type(m.binaries) == "table" and #m.binaries > 0 then
                    for _, b in ipairs(m.binaries) do
                        local d = fs.isdir(b) and b or util.dirname(b)
                        if d ~= "" and fs.isdir(d) and not mSeen[d] then
                            mSeen[d] = true
                            mDirs[#mDirs + 1] = d
                        end
                    end
                end
                if m.prefix and m.prefix ~= "" then
                    local binDir = util.join(m.prefix, "bin")
                    if fs.isdir(binDir) and not mSeen[binDir] then
                        mSeen[binDir] = true
                        mDirs[#mDirs + 1] = binDir
                    end
                end
                if mSig ~= "" then
                    _binDirCache[k] = { sig = mSig, dirs = mDirs }
                end
            end
            for _, d in ipairs(mDirs) do
                if not seen[d] then
                    seen[d] = true
                    dirs[#dirs + 1] = d
                end
            end
        end
    end
    return dirs
end

-------------------------------------------------------------------------------
-- Scope object: strictly isolated per-port / per-plugin dependency container
-------------------------------------------------------------------------------
local ScopeMT = {}
ScopeMT.__index = ScopeMT

local function new_empty_scope(st, allManifests, closureKeys, opts)
    opts = opts or {}
    local execKeys = opts.installation_closure_keys or closureKeys
    -- Red Line 3 (`VisibilityClosure ⊆ InstallationClosure`): `PATH` (`bin_dirs`) exposes ONLY
    -- declared `VisibilityClosure` prefixes — NEVER private transitive dependencies!
    local binDirs = M.collect_bin_dirs(allManifests, closureKeys)
    local readRoots = util.deepcopy(opts.read_roots or {})
    -- Strictly add ONLY declared closure prefixes to `readRoots` (NEVER blanket `st.root`!).
    local seenRead = {}
    for _, r in ipairs(readRoots) do seenRead[r] = true end
    local function add_prefix_list(keys)
        for _, k in ipairs(keys or {}) do
            local m = allManifests[k]
            if m and m.prefix and m.prefix ~= "" and not seenRead[m.prefix] then
                seenRead[m.prefix] = true
                readRoots[#readRoots + 1] = m.prefix
            end
        end
    end
    add_prefix_list(closureKeys)
    add_prefix_list(opts.runtime_closure_keys)
    add_prefix_list(opts.consume_closure_keys)
    -- Register exact single-file executables (NEVER parent directories!) from InstallationClosure
    -- so declared build/tool plugins (e.g. cc -> c-toolchain -> clang) can invoke their declared
    -- binaries under `clean_env = true` while preserving strict `VisibilityClosure` for Lua APIs!
    local declaredExecFiles = {}
    local seenExecFile = {}
    local function add_exec_file(p)
        if type(p) == "string" and p ~= "" and util.isabs(p) and not seenExecFile[p] then
            seenExecFile[p] = true
            declaredExecFiles[#declaredExecFiles + 1] = p
        end
    end
    for _, k in ipairs(execKeys or {}) do
        local m = allManifests[k]
        if m then
            exec.register_manifest_executables(m)
            if type(m.bin_map) == "table" then
                for _, p in pairs(m.bin_map) do add_exec_file(p) end
            end
            if type(m.ext_bin) == "string" and m.ext_bin ~= "" then
                add_exec_file(m.ext_bin)
            end
            if type(m.allowed_executables) == "table" then
                for _, p in ipairs(m.allowed_executables) do add_exec_file(p) end
            end
            if type(m.binaries) == "table" then
                for _, p in ipairs(m.binaries) do
                    if type(p) == "string" and p ~= "" and util.isabs(p) and not fs.isdir(p) then
                        add_exec_file(p)
                    end
                end
            end
        end
    end
    -- Permit exact single-file stat/read ONLY for declared executables (NEVER parent directories!)
    -- so compiler/tool drivers can verify `fs.isfile(dep.bin_map[name])` without directory escalation.
    for _, f in ipairs(declaredExecFiles) do
        if not seenRead[f] then
            seenRead[f] = true
            readRoots[#readRoots + 1] = f
        end
    end
    local storePol = opts._store_policy or (st and config.read_policy(st) or {})
    local effPerms = sandbox.synthesize_permissions(opts.permissions, storePol, opts.user_grant, {
        owner_id = opts.owner_id,
    })
    if type(effPerms.fs_read) == "table" then
        for _, p in ipairs(effPerms.fs_read) do readRoots[#readRoots + 1] = p end
    end
    if effPerms.store_config_read == true and st and st.root and st.root ~= "" then
        for _, cfgPath in ipairs({ util.join(st.root, "gcpkg.yaml"), util.join(st.root, ".gcpkg", "config.yaml") }) do
            if not seenRead[cfgPath] then
                seenRead[cfgPath] = true
                readRoots[#readRoots + 1] = cfgPath
            end
        end
    end
    local writeRoots = util.deepcopy(opts.write_roots or {})
    local permFsWrite = {}
    if type(effPerms.fs_write) == "table" then
        for _, p in ipairs(effPerms.fs_write) do
            writeRoots[#writeRoots + 1] = p
            permFsWrite[#permFsWrite + 1] = p
        end
    end
    local allowedExecRoots = {}
    for _, d in ipairs(binDirs) do allowedExecRoots[#allowedExecRoots + 1] = d end
    for _, f in ipairs(declaredExecFiles) do allowedExecRoots[#allowedExecRoots + 1] = f end
    for _, r in ipairs(readRoots) do allowedExecRoots[#allowedExecRoots + 1] = r end
    for _, r in ipairs(writeRoots) do allowedExecRoots[#allowedExecRoots + 1] = r end

    local self = setmetatable({
        store = st,
        owner_id = opts.owner_id,
        lifecycle = opts.lifecycle or "build", -- "build" | "use_consume" | "use_activate" | "plugin" | "run"
        all_manifests = allManifests,
        closure_keys = closureKeys,
        installation_closure_keys = execKeys,
        runtime_closure_keys = opts.runtime_closure_keys,
        consume_closure_keys = opts.consume_closure_keys,
        direct_runtime_keys = opts.direct_runtime_keys or {},
        direct_consume_keys = opts.direct_consume_keys or {},
        direct_build_keys = opts.direct_build_keys or {},
        dep_aliases = util.deepcopy(opts.dep_aliases or {}), -- alias -> manifestKey
        direct_key_set = {},
        manifests_by_key = {},
        manifests_by_id = {},
        ambiguous_ids = {},    -- portId -> list of distinct direct keys when same port has >1 output/variant
        instances_by_key = {},
        api_by_id = {},
        api_by_cap = {},       -- cap -> list of { key, id, api, provides_entry, priority, is_direct }
        services = {},         -- category -> list of { name, impl, priority, owner_key, owner_id }
        hooks = {},            -- event -> list of { fn, priority, owner_key, owner_id }
        commands = {},         -- cmdName -> { handler, summary, owner_key, owner_id }
        abi_axes_list = {},    -- list of { name, impl, priority, owner_key, owner_id }
        modules = {},          -- modName -> table (exported to scoped `require()`)
        bin_dirs = binDirs,
        _declared_exec_files = declaredExecFiles,
        read_roots = readRoots,
        write_roots = writeRoots,
        _perm_fs_write = permFsWrite,
        _sub_scopes = {},
        allowed_exec_roots = allowedExecRoots,
        slot_root = opts.slot_root,
        permissions = effPerms,
        effective_permissions = effPerms,
    }, ScopeMT)
    for _, k in ipairs(self.direct_runtime_keys) do self.direct_key_set[k] = true end
    for _, k in ipairs(self.direct_consume_keys) do self.direct_key_set[k] = true end
    for _, k in ipairs(self.direct_build_keys) do self.direct_key_set[k] = true end

    -- Track direct multi-instance / multi-output ambiguities per portId (`E_AMBIGUOUS_DEPENDENCY`, §9.2).
    local directById = {}
    for _, k in ipairs(util.uniq(util.concat(self.direct_runtime_keys, self.direct_consume_keys, self.direct_build_keys))) do
        local m = allManifests[k]
        if m and m.name then
            local b = directById[m.name]
            if not b then b = {}; directById[m.name] = b end
            b[#b + 1] = k
        end
    end
    for pid, list in pairs(directById) do
        if #list > 1 then self.ambiguous_ids[pid] = list end
    end

    -- Populate manifests_by_key & manifests_by_id with strict precedence:
    -- direct runtime > direct consume > runtime closure > direct build > remaining closure.
    for _, k in ipairs(closureKeys or {}) do
        local m = allManifests[k]
        if m then
            self.manifests_by_key[k] = m
            if m.name then self.manifests_by_id[m.name] = m end
        end
    end
    for _, k in ipairs(self.direct_build_keys) do
        local m = allManifests[k]
        if m and m.name then self.manifests_by_id[m.name] = m end
    end
    for _, k in ipairs(self.runtime_closure_keys or {}) do
        local m = allManifests[k]
        if m and m.name then self.manifests_by_id[m.name] = m end
    end
    for _, k in ipairs(self.direct_consume_keys) do
        local m = allManifests[k]
        if m and m.name then self.manifests_by_id[m.name] = m end
    end
    for _, k in ipairs(self.direct_runtime_keys) do
        local m = allManifests[k]
        if m and m.name then self.manifests_by_id[m.name] = m end
    end
    return self
end

function ScopeMT:dep(idOrCap)
    idOrCap = tostring(idOrCap or "")
    if self.dep_aliases and self.dep_aliases[idOrCap] then
        return self.manifests_by_key[self.dep_aliases[idOrCap]]
    end
    if self.manifests_by_key[idOrCap] then return self.manifests_by_key[idOrCap] end
    if self.ambiguous_ids and self.ambiguous_ids[idOrCap] then
        error("E_AMBIGUOUS_DEPENDENCY: multiple distinct outputs/variants of '" .. idOrCap
              .. "' are present in scope (" .. table.concat(self.ambiguous_ids[idOrCap], ", ")
              .. "); disambiguate using edge alias `as:` or exact output key")
    end
    if self.manifests_by_id[idOrCap] then return self.manifests_by_id[idOrCap] end
    if features.is_capability(idOrCap) then
        local req = features.parse_capability(idOrCap)
        local list = self.api_by_cap[req.cap]
        if list then
            for _, entry in ipairs(list) do
                if features.capability_satisfies(entry.provides_entry, req) then
                    return self.manifests_by_key[entry.key]
                end
            end
        end
        for _, k in ipairs(self.closure_keys) do
            local m = self.manifests_by_key[k]
            if m and type(m.provides) == "table" then
                for _, prov in ipairs(features.normalize_provides(m.provides)) do
                    if features.capability_satisfies(prov, req) then
                        return m
                    end
                end
            end
        end
    end
    return nil
end

function ScopeMT:consume_deps()
    local keys = self.consume_closure_keys or self.direct_consume_keys or {}
    local out = {}
    for _, k in ipairs(keys) do
        local m = self.manifests_by_key[k] or self.all_manifests[k]
        if m then out[#out + 1] = m end
    end
    return out
end

function ScopeMT:deps()
    local keys = self.runtime_closure_keys or self.closure_keys
    local out = {}
    for _, k in ipairs(keys) do
        local m = self.manifests_by_key[k] or self.all_manifests[k]
        if m then out[#out + 1] = m end
    end
    return out
end

function ScopeMT:all_deps()
    local out = {}
    for _, k in ipairs(self.closure_keys) do
        local m = self.manifests_by_key[k]
        if m then out[#out + 1] = m end
    end
    return out
end

function ScopeMT:build_deps()
    local out = {}
    for _, k in ipairs(self.direct_build_keys or {}) do
        local m = self.manifests_by_key[k]
        if m then out[#out + 1] = m end
    end
    return out
end

function ScopeMT:has(idOrCap)
    if self.api_by_id[idOrCap] then return true end
    if features.is_capability(idOrCap) then
        local req = features.parse_capability(idOrCap)
        local list = self.api_by_cap[req.cap]
        if list then
            for _, entry in ipairs(list) do
                if features.capability_satisfies(entry.provides_entry, req) then
                    return true
                end
            end
        end
    end
    return false
end

-- Strict dependency-scoped plugin lookup (`E_UNDECLARED_PLUGIN_DEPENDENCY`).
function ScopeMT:use(idOrCap)
    idOrCap = tostring(idOrCap or "")
    if self.api_by_id[idOrCap] ~= nil then
        return self.api_by_id[idOrCap]
    end
    if features.is_capability(idOrCap) then
        local req = features.parse_capability(idOrCap)
        local list = self.api_by_cap[req.cap]
        if list then
            for _, entry in ipairs(list) do
                if features.capability_satisfies(entry.provides_entry, req) then
                    return entry.api
                end
            end
        end
        error("E_UNDECLARED_PLUGIN_DEPENDENCY: capability '" .. idOrCap
              .. "' is not provided by any declared dependency of this port")
    end
    error("E_UNDECLARED_PLUGIN_DEPENDENCY: plugin '" .. idOrCap
          .. "' is not in this port's declared dependency closure")
end

-- Return all providers of capability `capSpec` in this scope.
function ScopeMT:use_all(capSpec)
    local req = features.parse_capability(capSpec)
    local out = {}
    for _, entry in ipairs(self.api_by_cap[req.cap] or {}) do
        if features.capability_satisfies(entry.provides_entry, req) then
            out[#out + 1] = { id = entry.id, key = entry.key, api = entry.api, provides = entry.provides_entry }
        end
    end
    return out
end

function ScopeMT:service(category, name)
    local list = self.services[category]
    if not list then return nil end
    for _, item in ipairs(list) do
        if name == nil or item.name == name then
            return item.impl, item
        end
    end
    return nil
end

function ScopeMT:services_in(category)
    return util.deepcopy(self.services[category] or {})
end

function ScopeMT:select_service(category, opts)
    opts = opts or {}
    local list = self.services[category] or {}
    if opts.name then
        for _, item in ipairs(list) do
            if item.name == opts.name then return item.impl, item end
        end
        return nil
    end
    for _, item in ipairs(list) do
        if type(opts.predicate) ~= "function" or opts.predicate(item.impl, item) then
            return item.impl, item
        end
    end
    return nil
end

function ScopeMT:collect(event, ...)
    local out = {}
    for _, item in ipairs(self.hooks[event] or {}) do
        local res = item.fn(...)
        if res ~= nil then out[#out + 1] = res end
    end
    return out
end

function ScopeMT:abi_axes()
    return self.abi_axes_list
end

function ScopeMT:resolve_module(modName)
    if modName == "gcpkg.fs" then return self:fs() end
    return self.modules[modName]
end

function ScopeMT:path_env()
    return table.concat(self.bin_dirs, util.path_sep())
end

local function prepare_exec_opts(self, opts)
    opts = util.deepcopy(opts or {})
    local env = util.deepcopy(opts.env or {})
    local scopePath = self:path_env()
    if env.PATH and env.PATH ~= "" and scopePath ~= "" then
        env.PATH = env.PATH .. util.path_sep() .. scopePath
    elseif scopePath ~= "" then
        env.PATH = scopePath
    end
    if opts.clean_env == nil then opts.clean_env = true end
    -- Store-containment invariant: under clean_env, NEVER let child processes default TMPDIR/TEMP/TMP to `/tmp`!
    if opts.clean_env == true and self.store and type(self.store.root) == "string" and self.store.root ~= "" then
        if not env.TMPDIR or env.TMPDIR == "" then
            local stTmp = util.join(self.store.root, ".gcpkg", "tmp")
            if not _storeTmpMade[stTmp] then
                pcall(fs.mkdirs, stTmp)
                _storeTmpMade[stTmp] = true
            end
            env.TMPDIR = stTmp
            if not env.TEMP or env.TEMP == "" then env.TEMP = stTmp end
            if not env.TMP or env.TMP == "" then env.TMP = stTmp end
        end
    end
    opts.env = env
    opts.allowed_exec_roots = self.allowed_exec_roots
    opts.allow_host_exec = (self.permissions and (self.permissions.is_authorized_channel == true or self.permissions.host_mutate == true))
    opts.allow_host_mutate = (self.permissions and self.permissions.host_mutate == true)
    if not opts.limits and self.permissions and self.permissions.limits then
        opts.limits = self.permissions.limits
    end
    return opts
end

function ScopeMT:register_allowed_exec(fullPath)
    local authorized = self.permissions
        and (self.permissions.is_authorized_channel == true or self.permissions.host_mutate == true)
    if not authorized then
        error("E_SANDBOX_VIOLATION: register_allowed_exec requires authorized channel permission")
    end
    return exec.register_allowed_exec(fullPath, "channel_probe", self.owner_id or "channel")
end

function ScopeMT:exec(cmd, opts)
    if self.permissions and self.permissions.exec == false then
        error("E_SANDBOX_VIOLATION: process execution denied by permissions.exec=false")
    end
    -- Strictly enforce C++20 full-path executable allowlist for EVERY plugin/port invocation!
    exec.set_allowlist_enforced(true)
    return exec.run(cmd, prepare_exec_opts(self, opts))
end

function ScopeMT:parallel_exec(tasks, opts)
    if self.permissions and self.permissions.exec == false then
        error("E_SANDBOX_VIOLATION: parallel process execution denied by permissions.exec=false")
    end
    exec.set_allowlist_enforced(true)
    local baseOpts = prepare_exec_opts(self, opts)
    local norm = {}
    for i, t in ipairs(tasks or {}) do
        local topts = prepare_exec_opts(self, {
            cwd = t.cwd or baseOpts.cwd,
            env = t.env or baseOpts.env,
            log = t.log or baseOpts.log,
            clean_env = (t.clean_env ~= nil) and t.clean_env or baseOpts.clean_env,
            quiet = t.quiet,
            limits = t.limits or baseOpts.limits,
        })
        norm[i] = {
            cmd = t.cmd or t.argv or t,
            cwd = topts.cwd,
            env = topts.env,
            log = topts.log,
            quiet = topts.quiet,
            opts = topts,
        }
    end
    return exec.parallel_run(norm, baseOpts)
end

function ScopeMT:capture(cmd, opts)
    if self.permissions and self.permissions.exec == false then
        error("E_SANDBOX_VIOLATION: process capture denied by permissions.exec=false")
    end
    exec.set_allowlist_enforced(true)
    return exec.capture(cmd, prepare_exec_opts(self, opts))
end

function ScopeMT:spawn_channel(cmd, opts)
    if self.permissions and self.permissions.exec == false then
        error("E_SANDBOX_VIOLATION: process channel spawn denied by permissions.exec=false")
    end
    exec.set_allowlist_enforced(true)
    return exec.spawn_channel(cmd, prepare_exec_opts(self, opts))
end

function ScopeMT:channel_read(h, stream, maxBytes) return exec.channel_read(h, stream, maxBytes) end
function ScopeMT:channel_write(h, data, stream) return exec.channel_write(h, data, stream) end
function ScopeMT:channel_close(h, stream) return exec.channel_close(h, stream) end
function ScopeMT:channel_close_stdin(h) return exec.channel_close(h, 0) end
function ScopeMT:poll_channels(handles, timeoutMs, includeStdin) return exec.poll_channels(handles, timeoutMs, includeStdin) end
function ScopeMT:poll_pid(h) return exec.poll_pid(h) end
function ScopeMT:stop_pid(h, timeoutMs) return exec.stop_pid(h, timeoutMs) end

function ScopeMT:set_build_roots(newWriteRoots, slotRoot)
    local function update_one(sc, applySlot)
        local wr = sc.write_roots
        for i = #wr, 1, -1 do wr[i] = nil end
        for _, r in ipairs(newWriteRoots or {}) do wr[#wr + 1] = r end
        for _, r in ipairs(sc._perm_fs_write or {}) do wr[#wr + 1] = r end
        local er = sc.allowed_exec_roots
        for i = #er, 1, -1 do er[i] = nil end
        for _, d in ipairs(sc.bin_dirs or {}) do er[#er + 1] = d end
        for _, f in ipairs(sc._declared_exec_files or {}) do er[#er + 1] = f end
        for _, r in ipairs(sc.read_roots or {}) do er[#er + 1] = r end
        for _, r in ipairs(wr) do er[#er + 1] = r end
        if applySlot then
            sc.slot_root = slotRoot
        end
    end
    update_one(self, true)
    for _, sub in ipairs(self._sub_scopes or {}) do
        update_one(sub, false)
    end
end

function ScopeMT:allow_root(dir, writable)
    if type(dir) ~= "string" or dir == "" then return end
    local seen = {}
    local function grant_one(sc)
        if not sc or seen[sc] then return end
        seen[sc] = true
        sc.read_roots = sc.read_roots or {}
        if not util.contains(sc.read_roots, dir) then
            sc.read_roots[#sc.read_roots + 1] = dir
        end
        if writable then
            sc.write_roots = sc.write_roots or {}
            if not util.contains(sc.write_roots, dir) then
                sc.write_roots[#sc.write_roots + 1] = dir
            end
        end
        sc.allowed_exec_roots = sc.allowed_exec_roots or {}
        if not util.contains(sc.allowed_exec_roots, dir) then
            sc.allowed_exec_roots[#sc.allowed_exec_roots + 1] = dir
        end
        for _, sub in ipairs(sc._sub_scopes or {}) do
            grant_one(sub)
        end
    end
    grant_one(self)
end

function ScopeMT:fs()
    return sandbox.make_fs_proxy({
        owner_id = self.owner_id,
        read_roots = self.read_roots,
        write_roots = self.write_roots,
        slot_root = self.slot_root,
        canon_cache = _sharedCanonRootCache,
        unrestricted_read = (self.permissions and self.permissions.unrestricted_read == true),
        allow_external_symlink = (self.permissions and self.permissions.allow_external_symlink == true),
    })
end

function ScopeMT:secret(name)
    return sandbox.make_secret_fn(self.permissions)(name)
end

-- Load a native `.so` plugin strictly from a manifest inside this scope.
function ScopeMT:plugin(portId)
    local m = self:dep(portId)
    if not m then
        error("E_UNDECLARED_PLUGIN_DEPENDENCY: native plugin '" .. tostring(portId)
              .. "' is not in this scope's declared dependencies")
    end
    local plugins = require("gcpkg.plugins")
    return plugins.load_from_manifest(self, m)
end

-------------------------------------------------------------------------------
-- Instantiate a plugin manifest inside an isolated Scope
-------------------------------------------------------------------------------
local function attach_plugin_exports(targetScope, manifest, res)
    if type(res) ~= "table" then return end
    local ownerKey = manifest.key
    local ownerId = manifest.name or ownerKey

    local api = res.api ~= nil and res.api or res
    local isDirect = targetScope.direct_key_set and (targetScope.direct_key_set[ownerKey] == true)
    if isDirect or targetScope.api_by_id[ownerId] == nil then
        targetScope.api_by_id[ownerId] = api
    end
    targetScope.api_by_id[ownerKey] = api

    for _, prov in ipairs(features.normalize_provides(manifest.provides)) do
        local list = targetScope.api_by_cap[prov.cap]
        if not list then list = {}; targetScope.api_by_cap[prov.cap] = list end
        list[#list + 1] = {
            key = ownerKey,
            id = ownerId,
            api = api,
            provides_entry = prov,
            priority = tonumber(res.priority) or 100,
            is_direct = isDirect,
        }
        table.sort(list, function(a, b)
            if a.is_direct ~= b.is_direct then return a.is_direct == true end
            if a.priority ~= b.priority then return a.priority < b.priority end
            return a.id < b.id
        end)
    end

    if type(res.modules) == "table" then
        for modName, modVal in pairs(res.modules) do
            targetScope.modules[tostring(modName)] = modVal
        end
    end

    if type(res.services) == "table" then
        for cat, entries in pairs(res.services) do
            local bucket = targetScope.services[cat]
            if not bucket then bucket = {}; targetScope.services[cat] = bucket end
            if type(entries) == "table" then
                if entries.impl or entries.fn then
                    bucket[#bucket + 1] = {
                        name = entries.name or ownerId,
                        impl = entries.impl or entries,
                        priority = tonumber(entries.priority) or 100,
                        owner_key = ownerKey,
                        owner_id = ownerId,
                    }
                else
                    for svcName, svcDef in pairs(entries) do
                        local impl = (type(svcDef) == "table" and svcDef.impl) or svcDef
                        local prio = (type(svcDef) == "table" and tonumber(svcDef.priority)) or 100
                        bucket[#bucket + 1] = {
                            name = (type(svcDef) == "table" and svcDef.name) or tostring(svcName),
                            impl = impl,
                            priority = prio,
                            owner_key = ownerKey,
                            owner_id = ownerId,
                        }
                    end
                end
                table.sort(bucket, function(a, b)
                    if a.priority ~= b.priority then return a.priority < b.priority end
                    return a.name < b.name
                end)
            end
        end
    end

    if type(res.hooks) == "table" then
        for ev, fnOrSpec in pairs(res.hooks) do
            local bucket = targetScope.hooks[ev]
            if not bucket then bucket = {}; targetScope.hooks[ev] = bucket end
            local fn = type(fnOrSpec) == "function" and fnOrSpec or (type(fnOrSpec) == "table" and fnOrSpec.fn)
            local prio = (type(fnOrSpec) == "table" and tonumber(fnOrSpec.priority)) or 100
            if type(fn) == "function" then
                bucket[#bucket + 1] = {
                    fn = fn,
                    priority = prio,
                    owner_key = ownerKey,
                    owner_id = ownerId,
                }
                table.sort(bucket, function(a, b)
                    if a.priority ~= b.priority then return a.priority < b.priority end
                    return a.owner_id < b.owner_id
                end)
            end
        end
    end

    if type(res.commands) == "table" then
        for cmdName, cmdSpec in pairs(res.commands) do
            targetScope.commands[tostring(cmdName)] = {
                name = tostring(cmdName),
                handler = type(cmdSpec) == "function" and cmdSpec or (type(cmdSpec) == "table" and cmdSpec.handler),
                summary = type(cmdSpec) == "table" and (cmdSpec.summary or "") or "",
                owner_key = ownerKey,
                owner_id = ownerId,
            }
        end
    end

    if type(res.safety_policy) == "table" then
        safety.register_policy(res.safety_policy, ownerId)
    end
    if type(res.os_runtime_hints) == "table" and type(res.os_runtime_hints.os) == "string" then
        safety.register_os_hints(res.os_runtime_hints.os, res.os_runtime_hints)
    end

    if type(res.abi_axes) == "table" then
        for _, axis in ipairs(res.abi_axes) do
            if type(axis) == "table" and axis.name then
                targetScope.abi_axes_list[#targetScope.abi_axes_list + 1] = {
                    name = tostring(axis.name),
                    priority = tonumber(axis.priority) or 100,
                    impl = axis,
                    owner_key = ownerKey,
                    owner_id = ownerId,
                }
            end
        end
        table.sort(targetScope.abi_axes_list, function(a, b)
            if a.priority ~= b.priority then return a.priority < b.priority end
            return a.name < b.name
        end)
    end
end

-- Create a fresh isolated Scope for a port/task whose declared installed dependency
-- closure is `closureKeys`. Every plugin in the closure is instantiated in topological
-- order inside its own sub-scope (containing only THAT plugin's own runtime_deps!) and
-- sealed `_ENV`.
function M.create_scope(st, closureKeys, opts)
    opts = opts or {}
    local allManifests = opts.all_manifests or (st and store.all_manifests(st) or {})
    local expanded = M.expand_closure(allManifests, closureKeys or {})
    local ordered = topo_sort_keys(allManifests, expanded)
    local visibleExpanded = M.expand_visibility_closure(allManifests, closureKeys or {})
    local visibleOrdered = topo_sort_keys(allManifests, visibleExpanded)
    local visibleSet = {}
    for _, k in ipairs(visibleOrdered) do visibleSet[k] = true end
    local runtimeClosure = nil
    if type(opts.runtime_dep_keys) == "table" then
        runtimeClosure = topo_sort_keys(allManifests, M.expand_closure(allManifests, opts.runtime_dep_keys))
    end
    local consumeClosure = nil
    if type(opts.consume_dep_keys) == "table" then
        consumeClosure = topo_sort_keys(allManifests, M.expand_closure(allManifests, opts.consume_dep_keys))
    end

    local storePol = opts._store_policy or (st and config.read_policy(st) or {})
    -- Verify runtime dependency integrity of every plugin in the InstallationClosure first (shared memo table!).
    local verifiedMemo = opts._verified_memo or {}
    for _, k in ipairs(ordered) do
        local m = allManifests[k]
        if m and manifest_plugin_entry(m) then
            local ok, err = M.verify_runtime_closure(allManifests, k, verifiedMemo)
            if not ok then
                error("E_BROKEN_PLUGIN_DEPENDENCY: cannot activate installed plugin '"
                      .. tostring(m.name or k) .. "': " .. tostring(err))
            end
        end
    end

    local scopeOpts = util.merge(opts, {
        _store_policy = storePol,
        installation_closure_keys = ordered,
        runtime_closure_keys = runtimeClosure,
        consume_closure_keys = consumeClosure,
        direct_runtime_keys = opts.runtime_dep_keys or {},
        direct_consume_keys = opts.consume_dep_keys or {},
        direct_build_keys = opts.build_dep_keys or {},
    })
    -- Construct `rootScope` strictly over `VisibilityClosure` (`visibleOrdered ⊆ ordered`)!
    local rootScope = new_empty_scope(st, allManifests, visibleOrdered, scopeOpts)
    local instanceCache = {} -- key -> plugin factory return table (within THIS scope only)

    for _, k in ipairs(ordered) do
        local m = allManifests[k]
        local entryPath = manifest_plugin_entry(m)
        if entryPath then
            -- Build tight `plugin` lifecycle sub-scope containing ONLY `m`'s own VisibilityClosure!
            local directOwn = manifest_dep_keys(m, false, false)
            local ownInst = M.expand_closure(allManifests, directOwn)
            local ownVis = topo_sort_keys(allManifests, M.expand_visibility_closure(allManifests, directOwn))
            local subReadRoots = { m.prefix }
            if type(opts.plugin_read_roots) == "table" then
                for _, rr in ipairs(opts.plugin_read_roots) do
                    if type(rr) == "string" and rr ~= "" then
                        subReadRoots[#subReadRoots + 1] = rr
                    end
                end
            end
            local subScope = new_empty_scope(st, allManifests, ownVis, {
                _store_policy = storePol,
                lifecycle = "plugin",
                owner_id = m.name,
                installation_closure_keys = ownInst,
                direct_runtime_keys = directOwn,
                runtime_closure_keys = ownInst,
                read_roots = subReadRoots,
                write_roots = opts.write_roots,
                permissions = m.permissions or {},
                user_grant = opts.user_grant,
            })
            rootScope._sub_scopes[#rootScope._sub_scopes + 1] = subScope
            subScope.manifests_by_key[k] = m
            if m.name then subScope.manifests_by_id[m.name] = m end
            for _, dk in ipairs(ownVis) do
                if instanceCache[dk] and allManifests[dk] then
                    attach_plugin_exports(subScope, allManifests[dk], instanceCache[dk])
                end
            end

            local mod, _ = sandbox.load_file(entryPath, {
                port_dir = util.dirname(entryPath),
                extra_code_roots = { m.prefix },
                scope = subScope,
                permissions = subScope.permissions,
                canon_cache = _sharedCanonRootCache,
            })
            local res = nil
            if type(mod) == "table" and type(mod.init) == "function" then
                res = mod.init(subScope, util.deepcopy(m))
            elseif type(mod) == "function" then
                res = mod(subScope, util.deepcopy(m))
            elseif type(mod) == "table" then
                res = mod
            end
            instanceCache[k] = res or {}
            if visibleSet[k] then
                rootScope.instances_by_key[k] = instanceCache[k]
                attach_plugin_exports(rootScope, m, instanceCache[k])
            end
        end
    end

    return rootScope
end

-- Fast isolated `use_consume` scope for library/tool manifests:
-- skips full plugin instantiation & transitive graph sorting when `dm` and its
-- runtime/consume deps contain zero plugins (e.g. 80 C/C++ library atoms).
function M.create_use_scope(st, dm, opts)
    opts = opts or {}
    local allManifests = opts.all_manifests or (st and store.all_manifests(st) or {})
    local hasPlugin = (manifest_plugin_entry(dm) ~= nil)
    if not hasPlugin then
        local seen = { [dm.key] = true }
        local stack = {}
        for _, rk in ipairs(dm.runtime_deps or {}) do stack[#stack + 1] = extract_dep_key(rk) end
        for _, ck in ipairs(dm.consume_deps or {}) do stack[#stack + 1] = extract_dep_key(ck) end
        while #stack > 0 do
            local k = stack[#stack]; stack[#stack] = nil
            if k ~= "" and not seen[k] then
                seen[k] = true
                local cm = allManifests[k]
                if cm then
                    if manifest_plugin_entry(cm) then
                        hasPlugin = true
                        break
                    end
                    for _, rk in ipairs(cm.runtime_deps or {}) do
                        local nk = extract_dep_key(rk)
                        if nk ~= "" and not seen[nk] then stack[#stack + 1] = nk end
                    end
                end
            end
        end
    end
    if hasPlugin then
        return M.create_scope(st, { dm.key }, {
            all_manifests = allManifests,
            _store_policy = opts._store_policy,
            _verified_memo = opts._verified_memo,
            lifecycle = "use_consume",
            owner_id = dm.name,
            runtime_dep_keys = dm.runtime_deps or {},
            consume_dep_keys = dm.consume_deps or {},
            read_roots = { dm.prefix },
            permissions = dm.permissions or {},
        })
    end
    return new_empty_scope(st, allManifests, { dm.key }, {
        _store_policy = opts._store_policy,
        lifecycle = "use_consume",
        owner_id = dm.name,
        direct_runtime_keys = dm.runtime_deps or {},
        direct_consume_keys = dm.consume_deps or {},
        read_roots = { dm.prefix },
        permissions = dm.permissions or {},
    })
end

-------------------------------------------------------------------------------
-- Store-level CLI & `@store:<scheme>` activation (strictly installed-only!)
-------------------------------------------------------------------------------
-- Loads ONLY installed plugins from `st` whose `runtime_deps` closure is intact.
-- Respects `<store>/.gcpkg/store-active.yaml` pinning when multiple versions exist.
-- Empty store => 0 active plugins!
-- Select eligible installed plugin keys in `st` (respecting `store-active.yaml`,
-- host_id, ExecutionCompatibility, and optional predicate `filterFn(manifest)`).
local function select_installed_plugin_keys(st, opts, filterFn)
    opts = opts or {}
    local allManifests = opts.all_manifests or store.all_manifests(st)
    local activeSlots = store.read_active_slots(st)
    local explicitRoots = store.read_explicit_roots(st)
    local curHostId = store.host_id()
    local sys = gcpkg and gcpkg.sys
    local curHostProf = opts.host_profile_id
                        or ((sys and sys.os and sys.arch) and (sys.os() .. "-" .. sys.arch()) or nil)

    local byName = {}
    for k, m in pairs(allManifests) do
        if manifest_plugin_entry(m) and m.install_state ~= "retired" and m.status ~= "retired" then
            local skip = false
            if m.scope == "system" and m.host_id and m.host_id ~= "" and m.host_id ~= curHostId then
                skip = true
            end
            if not skip and type(m.native_plugin) == "table" and curHostProf
               and m.profile_id and m.profile_id ~= "" and m.profile_id ~= "host" and m.profile_id ~= "none"
               and m.profile_id ~= curHostProf then
                skip = true
            end
            if not skip and type(filterFn) == "function" and not filterFn(m) then
                skip = true
            end
            if not skip then
                local ok, err = M.verify_runtime_closure(allManifests, k)
                if not ok then
                    if opts.strict then
                        error("E_BROKEN_PLUGIN_DEPENDENCY: " .. tostring(err))
                    else
                        log.warn("E_BROKEN_PLUGIN_DEPENDENCY: skipping plugin " .. tostring(m.name or k) .. ": " .. tostring(err))
                    end
                else
                    local name = m.name or k
                    local bucket = byName[name]
                    if not bucket then bucket = {}; byName[name] = bucket end
                    bucket[#bucket + 1] = k
                end
            end
        end
    end

    local version = require("gcpkg.version")
    local selectedKeys = {}
    for _, name in ipairs(util.keys(byName)) do
        local keys = byName[name]
        table.sort(keys, function(ka, kb)
            local ma, mb = allManifests[ka], allManifests[kb]
            local c = version.compare(ma and ma.version or "0", mb and mb.version or "0")
            if c ~= 0 then return c < 0 end
            local sa = (ma and ma.scope == "store") and 1 or 0
            local sb = (mb and mb.scope == "store") and 1 or 0
            if sa ~= sb then return sa < sb end
            return ka < kb
        end)
        local pinned = activeSlots[name]
        if pinned and util.contains(keys, pinned) then
            selectedKeys[#selectedKeys + 1] = pinned
        else
            -- Installed ≠ Active (Boundary #37): prefer explicitly installed root over transitive-only installs.
            local explicitPick = nil
            for i = #keys, 1, -1 do
                if explicitRoots[keys[i]] then
                    explicitPick = keys[i]
                    break
                end
            end
            selectedKeys[#selectedKeys + 1] = explicitPick or keys[#keys]
        end
    end
    return selectedKeys, allManifests
end

-- Pure microkernel predicate: returns true iff an installed plugin's entry script
-- declares `abi_axes` (lets `resolve_profile_facts` instantiate ONLY ABI-axis plugins!).
function M.has_abi_axes_decl(m)
    local entryPath = manifest_plugin_entry(m)
    if not entryPath then return false end
    local txt = fs.read(entryPath)
    return type(txt) == "string" and txt:find("abi_axes", 1, true) ~= nil
end

function M.load_installed(st, opts)
    opts = opts or {}
    if not st then
        return new_empty_scope(nil, {}, {}, opts)
    end
    local selectedKeys, allManifests = select_installed_plugin_keys(st, opts, opts.filter)
    return M.create_scope(st, selectedKeys, {
        lifecycle = "plugin",
        all_manifests = allManifests,
        read_roots = opts.read_roots,
        plugin_read_roots = opts.plugin_read_roots,
        write_roots = opts.write_roots,
        permissions = opts.permissions,
    })
end

-- Targeted lazy lookup of a store-level `@store:<scheme>` / `@port-registry:<scheme>` provider:
-- activates ONLY plugins whose `provides:` actually matches `capSpec` (+ their runtime closure)!
function M.store_capability(st, capSpec, opts)
    if not st then return nil end
    local req = features.parse_capability(capSpec)
    local selectedKeys, allManifests = select_installed_plugin_keys(st, opts, function(m)
        if type(m.provides) ~= "table" then return false end
        for _, p in ipairs(features.normalize_provides(m.provides)) do
            if features.capability_satisfies(p, req) then return true end
        end
        return false
    end)
    if #selectedKeys == 0 then return nil end
    local scope = M.create_scope(st, selectedKeys, {
        lifecycle = "plugin",
        all_manifests = allManifests,
        plugin_read_roots = opts and opts.plugin_read_roots or nil,
        write_roots = opts and opts.write_roots or nil,
        permissions = opts and opts.permissions or nil,
    })
    if not scope:has(capSpec) then return nil end
    return scope:use(capSpec), scope
end

-- Look up an installed store-level CLI command (`E_COMMAND_NOT_INSTALLED` if missing).
function M.store_command(st, cmdName)
    if not st then return nil end
    local scope = M.load_installed(st)
    return scope.commands[cmdName], scope
end

-- Count of currently installed activatable plugins in `st` (pure metadata scan, zero side effects!).
function M.active_plugin_count(st)
    if not st then return 0 end
    local selectedKeys = select_installed_plugin_keys(st, {})
    return #selectedKeys
end

return M
