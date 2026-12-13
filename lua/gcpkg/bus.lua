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
local features = require("gcpkg.features")
local sandbox = require("gcpkg.sandbox")
local exec = require("gcpkg.exec")
local log = require("gcpkg.log")
local M = {}

-------------------------------------------------------------------------------
-- Helpers: manifest integrity & closure computation
-------------------------------------------------------------------------------
local function manifest_plugin_entry(m)
    if not m or type(m) ~= "table" then return nil end
    local rel = m.plugin_entry
    if type(rel) ~= "string" or rel == "" then return nil end
    local prefix = m.prefix or ""
    if prefix == "" then return nil end
    local full = util.isabs(rel) and rel or util.join(prefix, rel)
    if fs.isfile(full) then return full end
    return nil
end

local function manifest_dep_keys(m, includeBuild)
    local out = {}
    local seen = {}
    local function add(list)
        if type(list) ~= "table" then return end
        for _, v in ipairs(list) do
            local k = type(v) == "table" and (v.key or v.manifest_key) or tostring(v)
            if k and k ~= "" and not seen[k] then
                seen[k] = true
                out[#out + 1] = k
            end
        end
    end
    add(m.runtime_deps)
    if includeBuild then
        add(m.build_deps)
        add(m.deps)
    end
    return out
end

-- Recursively verify that every `runtime_deps` key in `manifest` exists in `allManifests`
-- and its installed `prefix` directory is present on disk (`E_BROKEN_PLUGIN_DEPENDENCY`).
function M.verify_runtime_closure(allManifests, rootKey, visited)
    visited = visited or {}
    if visited[rootKey] then return true end
    visited[rootKey] = true
    local m = allManifests[rootKey]
    if not m then
        return false, "missing manifest for dependency key '" .. tostring(rootKey) .. "'"
    end
    if m.prefix and m.prefix ~= "" and not fs.isdir(m.prefix) then
        return false, "installed prefix directory missing for '" .. tostring(rootKey) .. "': " .. tostring(m.prefix)
    end
    for _, depKey in ipairs(manifest_dep_keys(m, false)) do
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

-- Expand `seedKeys` with their transitive `runtime_deps` (and optionally `build_deps`
-- of the immediate seeds only — NEVER transitive build_deps!).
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

-- Collect bin directories from a set of manifests for strict `clean_env` PATH.
function M.collect_bin_dirs(allManifests, closureKeys)
    local dirs = {}
    local seen = {}
    for _, k in ipairs(closureKeys or {}) do
        local m = allManifests[k]
        if m then
            if type(m.binaries) == "table" and #m.binaries > 0 then
                for _, b in ipairs(m.binaries) do
                    local d = fs.isdir(b) and b or util.dirname(b)
                    if d ~= "" and fs.isdir(d) and not seen[d] then
                        seen[d] = true
                        dirs[#dirs + 1] = d
                    end
                end
            end
            if m.prefix and m.prefix ~= "" then
                local binDir = util.join(m.prefix, "bin")
                if fs.isdir(binDir) and not seen[binDir] then
                    seen[binDir] = true
                    dirs[#dirs + 1] = binDir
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
    local binDirs = M.collect_bin_dirs(allManifests, closureKeys)
    local readRoots = util.deepcopy(opts.read_roots or {})
    for _, k in ipairs(closureKeys or {}) do
        local m = allManifests[k]
        if m and m.prefix and m.prefix ~= "" then
            readRoots[#readRoots + 1] = m.prefix
        end
    end
    if st and st.root then
        readRoots[#readRoots + 1] = st.root
    end
    local perms = type(opts.permissions) == "table" and opts.permissions or {}
    if type(perms.fs_read) == "table" then
        for _, p in ipairs(perms.fs_read) do readRoots[#readRoots + 1] = p end
    end
    local writeRoots = util.deepcopy(opts.write_roots or {})
    if type(perms.fs_write) == "table" then
        for _, p in ipairs(perms.fs_write) do writeRoots[#writeRoots + 1] = p end
    end
    local self = setmetatable({
        store = st,
        all_manifests = allManifests,
        closure_keys = closureKeys,
        runtime_closure_keys = opts.runtime_closure_keys, -- nil => use closure_keys (backwards-compat)
        direct_runtime_keys = opts.direct_runtime_keys or {},
        direct_build_keys = opts.direct_build_keys or {},
        direct_key_set = {},
        manifests_by_key = {},
        manifests_by_id = {},
        instances_by_key = {},
        api_by_id = {},
        api_by_cap = {},       -- cap -> list of { key, id, api, provides_entry, priority, is_direct }
        services = {},         -- category -> list of { name, impl, priority, owner_key, owner_id }
        hooks = {},            -- event -> list of { fn, priority, owner_key, owner_id }
        commands = {},         -- cmdName -> { handler, summary, owner_key, owner_id }
        abi_axes_list = {},    -- list of { name, impl, priority, owner_key, owner_id }
        modules = {},          -- modName -> table (exported to scoped `require()`)
        bin_dirs = binDirs,
        read_roots = readRoots,
        write_roots = writeRoots,
        permissions = util.deepcopy(perms),
    }, ScopeMT)
    for _, k in ipairs(self.direct_runtime_keys) do self.direct_key_set[k] = true end
    for _, k in ipairs(self.direct_build_keys) do self.direct_key_set[k] = true end
    -- Populate manifests_by_key for all closure entries; for `manifests_by_id`,
    -- apply strict priority so runtime_deps & direct deps are NEVER overwritten
    -- by a build plugin's private transitive C libraries of another version!
    for _, k in ipairs(closureKeys or {}) do
        local m = allManifests[k]
        if m then
            self.manifests_by_key[k] = m
            if m.name then
                self.manifests_by_id[m.name] = m
            end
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
    for _, k in ipairs(self.direct_runtime_keys) do
        local m = allManifests[k]
        if m and m.name then self.manifests_by_id[m.name] = m end
    end
    return self
end

function ScopeMT:dep(idOrCap)
    idOrCap = tostring(idOrCap or "")
    if self.manifests_by_key[idOrCap] then return self.manifests_by_key[idOrCap] end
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
        -- Also match non-plugin manifests declaring `provides:`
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

function ScopeMT:deps()
    local keys = self.runtime_closure_keys or self.closure_keys
    local out = {}
    for _, k in ipairs(keys) do
        local m = self.manifests_by_key[k]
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

function ScopeMT:exec(cmd, opts)
    if self.permissions and self.permissions.exec == false then
        error("E_SANDBOX_VIOLATION: process execution denied by permissions.exec=false")
    end
    opts = util.deepcopy(opts or {})
    local env = util.deepcopy(opts.env or {})
    local scopePath = self:path_env()
    if env.PATH and env.PATH ~= "" and scopePath ~= "" then
        env.PATH = env.PATH .. util.path_sep() .. scopePath
    elseif scopePath ~= "" then
        env.PATH = scopePath
    end
    opts.env = env
    if opts.clean_env == nil then opts.clean_env = true end
    return exec.run(cmd, opts)
end

function ScopeMT:capture(cmd, opts)
    if self.permissions and self.permissions.exec == false then
        error("E_SANDBOX_VIOLATION: process capture denied by permissions.exec=false")
    end
    opts = util.deepcopy(opts or {})
    local env = util.deepcopy(opts.env or {})
    local scopePath = self:path_env()
    if env.PATH and env.PATH ~= "" and scopePath ~= "" then
        env.PATH = env.PATH .. util.path_sep() .. scopePath
    elseif scopePath ~= "" then
        env.PATH = scopePath
    end
    opts.env = env
    if opts.clean_env == nil then opts.clean_env = true end
    return exec.capture(cmd, opts)
end

function ScopeMT:spawn_channel(cmd, opts)
    if self.permissions and self.permissions.exec == false then
        error("E_SANDBOX_VIOLATION: process channel spawn denied by permissions.exec=false")
    end
    opts = util.deepcopy(opts or {})
    local env = util.deepcopy(opts.env or {})
    local scopePath = self:path_env()
    if env.PATH and env.PATH ~= "" and scopePath ~= "" then
        env.PATH = env.PATH .. util.path_sep() .. scopePath
    elseif scopePath ~= "" then
        env.PATH = scopePath
    end
    opts.env = env
    if opts.clean_env == nil then opts.clean_env = true end
    return exec.spawn_channel(cmd, opts)
end

function ScopeMT:channel_read(h, stream, maxBytes) return exec.channel_read(h, stream, maxBytes) end
function ScopeMT:channel_write(h, data) return exec.channel_write(h, data) end
function ScopeMT:channel_close(h, stream) return exec.channel_close(h, stream) end
function ScopeMT:channel_close_stdin(h) return exec.channel_close(h, 0) end
function ScopeMT:poll_channels(handles, timeoutMs, includeStdin) return exec.poll_channels(handles, timeoutMs, includeStdin) end
function ScopeMT:poll_pid(h) return exec.poll_pid(h) end
function ScopeMT:stop_pid(h, timeoutMs) return exec.stop_pid(h, timeoutMs) end

function ScopeMT:fs()
    return sandbox.make_fs_proxy({
        read_roots = self.read_roots,
        write_roots = self.write_roots,
        unrestricted_read = (self.permissions.fs_read == "*"),
        allow_external_symlink = (self.permissions.allow_external_symlink == true or self.permissions.host_mutate == true),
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
    local runtimeClosure = nil
    if type(opts.runtime_dep_keys) == "table" then
        runtimeClosure = topo_sort_keys(allManifests, M.expand_closure(allManifests, opts.runtime_dep_keys))
    end

    -- Verify runtime dependency integrity of every plugin in the closure first.
    for _, k in ipairs(ordered) do
        local m = allManifests[k]
        if m and manifest_plugin_entry(m) then
            local ok, err = M.verify_runtime_closure(allManifests, k)
            if not ok then
                error("E_BROKEN_PLUGIN_DEPENDENCY: cannot activate installed plugin '"
                      .. tostring(m.name or k) .. "': " .. tostring(err))
            end
        end
    end

    local scopeOpts = util.merge(opts, {
        runtime_closure_keys = runtimeClosure,
        direct_runtime_keys = opts.runtime_dep_keys or {},
        direct_build_keys = opts.build_dep_keys or {},
    })
    local rootScope = new_empty_scope(st, allManifests, ordered, scopeOpts)
    local instanceCache = {} -- key -> plugin factory return table (within THIS scope only)

    for _, k in ipairs(ordered) do
        local m = allManifests[k]
        local entryPath = manifest_plugin_entry(m)
        if entryPath then
            -- Build tight sub-scope for plugin `m` containing ONLY `m`'s own runtime_deps!
            local directOwn = manifest_dep_keys(m, false)
            local ownDeps = M.expand_closure(allManifests, directOwn)
            local subScope = new_empty_scope(st, allManifests, ownDeps, {
                direct_runtime_keys = directOwn,
                runtime_closure_keys = ownDeps,
                read_roots = { m.prefix },
                write_roots = opts.write_roots,
                permissions = m.permissions or {},
            })
            -- Allow a plugin to load its OWN compiled native `.so` via `scope:plugin(manifest.key)` (Boundary #50).
            subScope.manifests_by_key[k] = m
            if m.name then subScope.manifests_by_id[m.name] = m end
            for _, dk in ipairs(ownDeps) do
                if instanceCache[dk] and allManifests[dk] then
                    attach_plugin_exports(subScope, allManifests[dk], instanceCache[dk])
                end
            end

            local mod, _ = sandbox.load_file(entryPath, {
                port_dir = util.dirname(entryPath),
                extra_code_roots = { m.prefix },
                scope = subScope,
                permissions = m.permissions or {},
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
            rootScope.instances_by_key[k] = instanceCache[k]
            attach_plugin_exports(rootScope, m, instanceCache[k])
        end
    end

    return rootScope
end

-------------------------------------------------------------------------------
-- Store-level CLI & `@store:<scheme>` activation (strictly installed-only!)
-------------------------------------------------------------------------------
-- Loads ONLY installed plugins from `st` whose `runtime_deps` closure is intact.
-- Respects `<store>/.gcpkg/store-active.yaml` pinning when multiple versions exist.
-- Empty store => 0 active plugins!
function M.load_installed(st, opts)
    opts = opts or {}
    if not st then
        return new_empty_scope(nil, {}, {}, opts)
    end
    local allManifests = store.all_manifests(st)
    local activeSlots = store.read_active_slots(st)

    local curHostId = store.host_id()
    local sys = gcpkg and gcpkg.sys
    local curHostProf = opts.host_profile_id
                        or ((sys and sys.os and sys.arch) and (sys.os() .. "-" .. sys.arch()) or nil)

    -- Pick valid installed plugin manifests; skip broken, foreign-host system, or
    -- cross-triplet native `.so` plugins cleanly so multi-machine / multi-triplet Stores stay safe.
    local byName = {}
    for k, m in pairs(allManifests) do
        if manifest_plugin_entry(m) then
            local skip = false
            if m.scope == "system" and m.host_id and m.host_id ~= "" and m.host_id ~= curHostId then
                skip = true
            end
            if not skip and type(m.native_plugin) == "table" and curHostProf
               and m.profile_id and m.profile_id ~= "" and m.profile_id ~= "host"
               and m.profile_id ~= curHostProf then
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
        -- Boundary #37: sort multi-version installed slots deterministically:
        -- higher semver wins; on equal version, pure `store` (`source`) wins over `system` (`external`).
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
            selectedKeys[#selectedKeys + 1] = keys[#keys]
        end
    end

    return M.create_scope(st, selectedKeys, {
        all_manifests = allManifests,
        write_roots = opts.write_roots,
        permissions = opts.permissions,
    })
end

-- Look up a store-level `@store:<scheme>` / `@port-registry:<scheme>` provider strictly from installed plugins.
function M.store_capability(st, capSpec, opts)
    if not st then return nil end
    local scope = M.load_installed(st, opts)
    if not scope:has(capSpec) then return nil end
    return scope:use(capSpec), scope
end

-- Look up an installed store-level CLI command (`E_COMMAND_NOT_INSTALLED` if missing).
function M.store_command(st, cmdName)
    if not st then return nil end
    local scope = M.load_installed(st)
    return scope.commands[cmdName], scope
end

-- Count of currently active installed plugins in `st`.
function M.active_plugin_count(st)
    if not st then return 0 end
    local scope = M.load_installed(st)
    local n = 0
    for _ in pairs(scope.instances_by_key) do n = n + 1 end
    return n
end

return M
