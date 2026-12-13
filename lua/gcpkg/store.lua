-- gcpkg.store -- Local content-addressed store layout, OS-locked atomic staging,
-- top-level CLI active slot pinning, and dependency-scoped remote URI dispatch.
--
-- Invariants enforced:
--   - NO mutable global `<store>/bin/` directory (Boundary #39).
--   - Single-letter Windows drive paths (`C:\...`, `F:/...`) are ALWAYS local (Boundary #27).
--   - Remote URI schemes (`ssh://`, `ws://`, `adb://`, `s3://`, ...) are dispatched
--     strictly to an installed `@store:<scheme>` plugin in the control store; if not
--     installed, fails immediately with `E_STORE_PROTOCOL_NOT_INSTALLED`.
--   - Multi-process writes acquire OS advisory file locks via `fs.with_lock` (Boundary #59).
local fs = require("gcpkg.fs")
local json = require("gcpkg.json")
local yaml = require("gcpkg.yaml")
local util = require("gcpkg.util")
local paths = require("gcpkg.paths")
local M = {}

local SUBDIRS = { "src", "build", "pkg", "compdb", "logs", "manifest", "cache" }
local STATE_SUBDIRS = { "locks", "leases", "incoming", "instances" }

-- Parse a store specification into `{ kind = "local"|"remote", scheme, path, raw }`.
function M.parse_spec(raw)
    local s = tostring(raw or "")
    -- Windows drive letter (e.g. `F:\store` or `C:/store`) is ALWAYS local.
    if s:match("^[A-Za-z]:[/\\]") then
        return { kind = "local", scheme = "local", path = util.abs(s), raw = s }
    end
    local scheme, rest = s:match("^([a-z][a-z0-9+%.%-]+)://(.+)$")
    if scheme then
        if scheme == "file" then
            return { kind = "local", scheme = "local", path = util.abs(rest), raw = s }
        end
        return { kind = "remote", scheme = scheme, uri = s, authority_and_path = rest, raw = s }
    end
    -- Explicit `user@host:/path` shorthand -> ssh scheme
    if s:match("^[^/%s]+@[^:/%s]+:/") then
        return { kind = "remote", scheme = "ssh", uri = "ssh://" .. s, authority_and_path = s, raw = s }
    end
    return { kind = "local", scheme = "local", path = util.abs(s), raw = s }
end

function M.is_remote(raw)
    return M.parse_spec(raw).kind == "remote"
end

function M.new(root)
    local parsed = M.parse_spec(root)
    if parsed.kind ~= "local" then
        error("E_STORE_PROTOCOL_NOT_INSTALLED: store.new() expects a local path, got remote URI: " .. tostring(root))
    end
    root = util.join(parsed.path)
    if not paths.configured then
        paths.configure(root)
    else
        paths.allow_root(root)
    end
    local s = { root = root, state = util.join(root, ".gcpkg") }
    for _, name in ipairs(SUBDIRS) do
        s[name] = util.join(root, name)
        fs.mkdirs(s[name])
    end
    for _, name in ipairs(STATE_SUBDIRS) do
        s[name] = util.join(s.state, name)
        fs.mkdirs(s[name])
    end
    return s
end

-- Open an existing local store in read-only mode (does not create directories).
function M.open_readonly(root)
    local parsed = M.parse_spec(root)
    if parsed.kind ~= "local" then return nil end
    root = util.join(parsed.path)
    local s = { root = root, state = util.join(root, ".gcpkg") }
    for _, name in ipairs(SUBDIRS) do s[name] = util.join(root, name) end
    for _, name in ipairs(STATE_SUBDIRS) do s[name] = util.join(s.state, name) end
    return s
end

function M.sanitize_key(s)
    local out = tostring(s or ""):gsub("/", "__"):gsub("[^%w%.%-%+_]", "_")
    out = out:gsub("^_+", ""):gsub("_+$", "")
    if out == "" or out == "." or out == ".." then return "0" end
    return out
end

function M.key(name, version, variantHash)
    local base = M.sanitize_key(name) .. "-" .. M.sanitize_key(version or "0")
    if variantHash and tostring(variantHash) ~= "" then
        return base .. "-" .. M.sanitize_key(variantHash)
    end
    return base
end

function M.manifest_path(st, key)
    return util.join(st.manifest, key .. ".json")
end

-- Deterministic current-machine identity for guarding `scope == "system"` (`portable: false`)
-- manifests when a Store is mounted, copied, or synced across different machines.
local cachedHostId = nil
function M.host_id()
    if cachedHostId then return cachedHostId end
    local sys = gcpkg and gcpkg.sys
    local osName = sys and sys.os and sys.os() or "unknown"
    local archName = sys and sys.arch and sys.arch() or "unknown"
    local u = (sys and sys.uname and sys.uname()) or {}
    local host = u.nodename or u.hostname
                 or (sys and sys.getenv and (sys.getenv("HOSTNAME") or sys.getenv("COMPUTERNAME")))
                 or ""
    if host == "" and osName ~= "windows" and fs.isfile("/etc/hostname") then
        host = util.trim(fs.read("/etc/hostname") or "")
    end
    local mid = ""
    if osName ~= "windows" and fs.isfile("/etc/machine-id") then
        mid = util.trim(fs.read("/etc/machine-id") or ""):sub(1, 12)
    end
    local parts = { osName, archName }
    if host ~= "" then parts[#parts + 1] = host end
    if mid ~= "" then parts[#parts + 1] = mid end
    cachedHostId = table.concat(parts, ":")
    return cachedHostId
end

local function rebase_portable_prefix(val, oldPrefix, newPrefix)
    if type(val) == "string" then
        if oldPrefix ~= "" and oldPrefix ~= newPrefix and util.startswith(val, oldPrefix) then
            local tail = val:sub(#oldPrefix + 1)
            if tail == "" or tail:sub(1, 1) == "/" or tail:sub(1, 1) == "\\" then
                return newPrefix .. tail
            end
        end
        return val
    elseif type(val) == "table" then
        for k, v in pairs(val) do
            val[k] = rebase_portable_prefix(v, oldPrefix, newPrefix)
        end
        return val
    end
    return val
end

function M.read_manifest(st, key)
    local text = fs.read(M.manifest_path(st, key))
    if not text then return nil end
    local ok, value = pcall(json.decode, text)
    if not ok or type(value) ~= "table" then return nil end
    -- Rebase portable Store prefixes dynamically when a Store is moved or mounted at
    -- another path (or synced onto another machine) so `<store>/pkg/<key>` stays self-contained!
    if st and st.pkg and value.scope ~= "system" then
        local expected = util.join(st.pkg, value.key or key)
        local recorded = tostring(value.prefix or "")
        if recorded ~= "" and recorded ~= expected and fs.isdir(expected) then
            rebase_portable_prefix(value, recorded, expected)
            value.prefix = expected
        end
    end
    return value
end

function M.write_manifest(st, key, manifest)
    local target = M.manifest_path(st, key)
    local tmp = target .. ".tmp." .. tostring(os.time()) .. "." .. tostring(math.random(100000, 999999))
    fs.write(tmp, json.encode(manifest, true) .. "\n")
    if not fs.rename(tmp, target) then
        fs.write(target, json.encode(manifest, true) .. "\n")
        fs.rm(tmp)
    end
end

function M.delete_manifest(st, key)
    local p = M.manifest_path(st, key)
    if fs.isfile(p) then fs.rm(p) end
end

function M.list_manifests(st)
    if not fs.isdir(st.manifest) then return {} end
    local out = {}
    local entries = fs.listdir(st.manifest) or {}
    table.sort(entries)
    for _, name in ipairs(entries) do
        local key = name:match("^(.+)%.json$")
        if key then out[#out + 1] = key end
    end
    return out
end

function M.all_manifests(st)
    local out = {}
    for _, key in ipairs(M.list_manifests(st)) do
        local m = M.read_manifest(st, key)
        if m then
            m.key = m.key or key
            out[key] = m
        end
    end
    return out
end

function M.lock_path(st, key)
    return util.join(st.locks, M.sanitize_key(key) .. ".lock")
end

function M.with_key_lock(st, key, fn)
    return fs.with_lock(M.lock_path(st, key), fn)
end

local function rewrite_stage_prefix(val, stagePrefix, finalPrefix)
    if type(val) == "string" then
        if stagePrefix ~= "" and stagePrefix ~= finalPrefix and val:find(stagePrefix, 1, true) then
            local esc = stagePrefix:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
            local rep = finalPrefix:gsub("%%", "%%%%")
            return (val:gsub(esc, rep))
        end
        return val
    elseif type(val) == "table" then
        for k, v in pairs(val) do
            val[k] = rewrite_stage_prefix(v, stagePrefix, finalPrefix)
        end
        return val
    end
    return val
end

-- Two-phase atomic staging commit: pkg dir first, then manifest JSON.
function M.commit_staged(st, key, stagePrefix, manifest)
    local finalPrefix = util.join(st.pkg, key)
    local backupPrefix = util.join(st.pkg, ".old-" .. key .. "-" .. tostring(os.time()))
    if fs.isdir(finalPrefix) then
        fs.rename(finalPrefix, backupPrefix)
    end
    if not fs.rename(stagePrefix, finalPrefix) then
        if fs.isdir(backupPrefix) then fs.rename(backupPrefix, finalPrefix) end
        error("gcpkg.store: atomic commit failed for " .. tostring(key))
    end
    rewrite_stage_prefix(manifest, stagePrefix, finalPrefix)
    manifest.key = key
    manifest.prefix = finalPrefix
    manifest.prefix_rel = "pkg/" .. key
    M.write_manifest(st, key, manifest)
    if fs.isdir(backupPrefix) then fs.rm(backupPrefix) end
    return finalPrefix
end

-- Top-level Store CLI / `@store:<scheme>` active slot pinning (Boundary #37).
function M.active_slots_path(st)
    return util.join(st.state, "store-active.yaml")
end

function M.read_active_slots(st)
    local p = M.active_slots_path(st)
    if not fs.isfile(p) then return {} end
    local ok, doc = pcall(yaml.parse_file, p)
    return (ok and type(doc) == "table") and doc or {}
end

function M.set_active_slot(st, slotName, manifestKey)
    local doc = M.read_active_slots(st)
    doc[tostring(slotName)] = manifestKey
    fs.write(M.active_slots_path(st), json.encode(doc, true) .. "\n")
    return doc
end

-- Remove every active slot pin referencing `manifestKey` from `store-active.yaml`.
function M.unpin_key(st, manifestKey, dryRun)
    local doc = M.read_active_slots(st)
    local removed = {}
    for slot, k in pairs(doc) do
        if k == manifestKey then
            removed[#removed + 1] = slot
            doc[slot] = nil
        end
    end
    table.sort(removed)
    if #removed > 0 and not dryRun then
        if next(doc) == nil then
            local p = M.active_slots_path(st)
            if fs.isfile(p) then fs.rm(p) end
        else
            fs.write(M.active_slots_path(st), json.encode(doc, true) .. "\n")
        end
    end
    return removed
end

-- Prune any dangling pins in `store-active.yaml` whose manifest no longer exists.
function M.prune_dangling_pins(st, allManifests, dryRun)
    allManifests = allManifests or M.all_manifests(st)
    local doc = M.read_active_slots(st)
    local removed = {}
    for slot, k in pairs(doc) do
        if not allManifests[k] then
            removed[#removed + 1] = slot .. " -> " .. tostring(k)
            doc[slot] = nil
        end
    end
    table.sort(removed)
    if #removed > 0 and not dryRun then
        if next(doc) == nil then
            local p = M.active_slots_path(st)
            if fs.isfile(p) then fs.rm(p) end
        else
            fs.write(M.active_slots_path(st), json.encode(doc, true) .. "\n")
        end
    end
    return removed
end

-- Local derived native-plugin index (`.gcpkg/installed-plugins.json`, keyed strictly by `manifest.key`).
-- Authoritative truth is ALWAYS `<store>/manifest/*.json`; this index is rebuilt locally and NEVER transferred.
function M.plugin_index_path(st)
    return util.join(st.state, "installed-plugins.json")
end

function M.sync_plugin_index(st, allManifests)
    allManifests = allManifests or M.all_manifests(st)
    local byKey = {}
    local count = 0
    for _, key in ipairs(util.keys(allManifests)) do
        local m = allManifests[key]
        if type(m.native_plugin) == "table" then
            byKey[key] = {
                key = key,
                port = m.name,
                version = m.version,
                rel_path = m.native_plugin.rel_path,
                symbol = m.native_plugin.symbol,
                abi_mode = m.native_plugin.abi_mode,
                abi_major = m.native_plugin.abi_major,
                abi_minor = m.native_plugin.abi_minor,
                isolation = m.native_plugin.isolation,
                sha256 = m.native_plugin.sha256,
            }
            count = count + 1
        end
    end
    local idxPath = M.plugin_index_path(st)
    if count == 0 then
        if fs.isfile(idxPath) then fs.rm(idxPath) end
    else
        fs.mkdirs(st.state)
        fs.write(idxPath, json.encode({ schema = 2, by_key = byKey }, true) .. "\n")
    end
    return byKey
end

-- Cleanly purge ALL store artifacts owned by a single slot key (strictly bounded inside `st.root`).
function M.clean_slot_artifacts(st, key, manifest, opts)
    opts = opts or {}
    local cleaned = {}
    local seen = {}
    local function remove_path(p)
        if not p or p == "" then return end
        -- Boundary #79: use `norm_parent` so symlinks (incl. broken symlinks) inside
        -- `st.root` are detected and unlinked WITHOUT following symlink targets into `/usr/*`.
        local norm = paths.norm_parent(p)
        if seen[norm] then return end
        if not paths.is_inside(norm, st.root) then return end
        if fs.exists(p) or fs.is_symlink(p) then
            seen[norm] = true
            cleaned[#cleaned + 1] = p
            if not opts.dry_run then
                fs.rm(p)
            end
        end
    end

    if manifest and manifest.prefix then
        remove_path(manifest.prefix)
    end
    remove_path(util.join(st.pkg, key))
    if not opts.keep_src then
        remove_path(util.join(st.src, key))
    end
    remove_path(util.join(st.build, key))
    remove_path(M.compdb_json(st, key))
    remove_path(M.compdb_jsonl(st, key))
    if not opts.keep_logs then
        remove_path(M.log_path(st, key))
    end
    remove_path(M.manifest_path(st, key))

    local unpinned = M.unpin_key(st, key, opts.dry_run)
    return cleaned, unpinned
end

-- Active run leases for GC & uninstall protection (Boundary #59).
function M.write_lease(st, leaseId, payload)
    local p = util.join(st.leases, M.sanitize_key(leaseId) .. ".json")
    local rec = util.deepcopy(payload or {})
    if not rec.pid and gcpkg and gcpkg.sys and gcpkg.sys.pid then
        rec.pid = gcpkg.sys.pid()
    end
    fs.write(p, json.encode(rec, true) .. "\n")
    return p
end

function M.remove_lease(st, leaseId)
    local p = util.join(st.leases, M.sanitize_key(leaseId) .. ".json")
    if fs.isfile(p) then fs.rm(p) end
end

local function lease_is_alive(doc)
    if type(doc) ~= "table" then return false end
    local pid = tonumber(doc.pid)
    if pid and pid > 0 and gcpkg and gcpkg.sys and type(gcpkg.sys.pid_alive) == "function" then
        return gcpkg.sys.pid_alive(pid) == true
    end
    return true
end

function M.active_leased_keys(st)
    local pinned = {}
    if not fs.isdir(st.leases) then return pinned end
    for _, name in ipairs(fs.listdir(st.leases) or {}) do
        if name:match("%.json$") then
            local raw = fs.read(util.join(st.leases, name))
            local ok, doc = pcall(json.decode, raw or "{}")
            if ok and lease_is_alive(doc) then
                for _, k in ipairs(doc.keys or {}) do pinned[tostring(k)] = true end
            end
        end
    end
    return pinned
end

-- Prune stale lease JSON files whose owner PID has already terminated (Boundary #59).
function M.prune_stale_leases(st, dryRun)
    local removed = {}
    if not fs.isdir(st.leases) then return removed end
    for _, name in ipairs(fs.listdir(st.leases) or {}) do
        if name:match("%.json$") then
            local p = util.join(st.leases, name)
            local raw = fs.read(p)
            local ok, doc = pcall(json.decode, raw or "{}")
            if not ok or not lease_is_alive(doc) then
                removed[#removed + 1] = p
                if not dryRun then fs.rm(p) end
            end
        end
    end
    return removed
end

-- Resolve a remote store protocol provider strictly from installed plugins in `controlStore`.
function M.resolve_remote_provider(controlStore, uriSpec)
    local parsed = type(uriSpec) == "table" and uriSpec or M.parse_spec(uriSpec)
    if parsed.kind == "local" then return nil, parsed end
    local cap = "@store:" .. parsed.scheme
    local bus = require("gcpkg.bus")
    local prov = bus.store_capability(controlStore, cap)
    if not prov then
        error("E_STORE_PROTOCOL_NOT_INSTALLED: remote store scheme '" .. parsed.scheme
              .. "://' requires an installed provider for '" .. cap
              .. "' (install e.g. `gcpkg install plugins/store/" .. parsed.scheme .. "`)")
    end
    return prov, parsed
end

function M.compdb_jsonl(st, key) return util.join(st.compdb, key .. ".jsonl") end
function M.compdb_json(st, key) return util.join(st.compdb, key .. ".json") end
function M.log_path(st, key) return util.join(st.logs, key .. ".log") end
function M.fingerprint(parts) return table.concat(util.sorted_list(parts), "|") end

function M.is_fresh(manifest, fingerprint)
    if not manifest or manifest.fingerprint ~= fingerprint then return false end
    if manifest.prefix and tostring(manifest.prefix) ~= "" and not fs.isdir(manifest.prefix) then
        return false
    end
    return true
end

return M
