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
local STATE_SUBDIRS = {
    "locks", "leases", "incoming", "instances",
    "derivations", "provenance", "transactions", "work", "bindings", "host-state", "roots",
}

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
    s.store_id = M.ensure_store_id(s)
    return s
end

local function assert_writable(st, op)
    if type(st) == "table" and st.readonly == true then
        error("E_STORE_READONLY: refusing mutating store operation '" .. tostring(op or "write")
              .. "' on read-only store handle (" .. tostring(st.root) .. ")")
    end
end

local function decode_store_metadata(path, parser, opts)
    if not fs.isfile(path) then return {} end
    local ok, doc = pcall(parser, path)
    if not ok or type(doc) ~= "table" then
        local err = "E_STORE_METADATA_CORRUPT: failed to parse store metadata '" .. tostring(path)
            .. "'" .. (not ok and (": " .. tostring(doc)) or ": expected table")
        if opts and opts.allow_corrupt then
            return nil, err
        end
        error(err)
    end
    return doc
end

local function decode_json_file(path)
    return json.decode(fs.read(path) or "")
end

-- Open an existing local store in read-only mode (does not create directories; mutators throw E_STORE_READONLY).
function M.open_readonly(root)
    local parsed = M.parse_spec(root)
    if parsed.kind ~= "local" then return nil end
    root = util.join(parsed.path)
    local s = { root = root, state = util.join(root, ".gcpkg"), readonly = true }
    for _, name in ipairs(SUBDIRS) do s[name] = util.join(root, name) end
    for _, name in ipairs(STATE_SUBDIRS) do s[name] = util.join(s.state, name) end
    s.store_id = M.read_store_id(s)
    return s
end

function M.read_store_id(st)
    if not st or not st.state then return nil end
    local p = util.join(st.state, "store-id")
    if fs.isfile(p) then
        local id = util.trim(fs.read(p) or "")
        if id ~= "" then return id end
    end
    return nil
end

function M.ensure_store_id(st)
    assert_writable(st, "ensure_store_id")
    local existing = M.read_store_id(st)
    if existing then return existing end
    local function create_locked()
        local again = M.read_store_id(st)
        if again then return again end
        local sys = gcpkg and gcpkg.sys
        local seed = tostring(st.root) .. ":" .. tostring(os.time()) .. ":"
                     .. tostring(sys and sys.now_ms and sys.now_ms() or 0) .. ":"
                     .. tostring(sys and sys.pid and sys.pid() or 0) .. ":"
                     .. tostring(math.random(1, 2147483647))
        local sid = "store-" .. util.sha256(seed):sub(1, 24)
        fs.atomic_write(util.join(st.state, "store-id"), sid .. "\n")
        return sid
    end
    if st and st.locks and fs.isdir(st.locks) then
        return M.with_key_lock(st, "__store_id", create_locked)
    end
    return create_locked()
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

-- Unified §8.11/§8.12 physical primary key: `SlotKey ≡ OutputKey`.
function M.output_key(name, version, derivationDigest, outputName)
    outputName = (outputName and outputName ~= "") and tostring(outputName) or "default"
    local outDigest = util.canonical_hash("gcpkg.output.v1", {
        derivation_key = tostring(derivationDigest),
        output_name = outputName,
    })
    local base = M.sanitize_key(name) .. "-" .. M.sanitize_key(version or "0")
    if outputName ~= "default" then
        base = base .. "-" .. M.sanitize_key(outputName)
    end
    return base .. "-" .. outDigest:sub(1, 16), outDigest
end

-- Full-tree deterministic ContentDigest over files (content + exec bit), symlinks (raw target),
-- and empty directories (§8.11 Contract 1 / §9.4).
function M.compute_tree_digest(dirPath)
    if not dirPath or not fs.isdir(dirPath) then return nil end
    local tree = fs.walk_tree(dirPath) or {}
    local fileRels = {}
    for _, item in ipairs(tree) do
        if item.type == "file" then
            fileRels[#fileRels + 1] = item.path
        end
    end
    local hashes = (#fileRels > 0) and fs.sha256_files(dirPath, fileRels) or {}
    local entries = util.empty_array()
    for _, item in ipairs(tree) do
        if item.type == "file" then
            local sha = hashes[item.path] or ""
            entries[#entries + 1] = { item.path, "file", item.executable == true, sha }
        elseif item.type == "symlink" then
            entries[#entries + 1] = { item.path, "symlink", false, tostring(item.target or "") }
        elseif item.type == "dir" then
            entries[#entries + 1] = { item.path, "dir", false, "" }
        end
    end
    return util.canonical_hash("gcpkg.content.v1", entries)
end

local function normalize_prefix_for_digest(val, pfx)
    if type(val) == "string" then
        if pfx ~= "" then
            local norm = val:gsub("\\", "/")
            if util.startswith(norm, pfx) then
                local tail = norm:sub(#pfx + 1)
                if tail == "" or tail:sub(1, 1) == "/" then
                    return "$PREFIX" .. tail
                end
            end
        end
        return val
    elseif type(val) == "table" then
        local out = {}
        local mt = getmetatable(val)
        if mt then setmetatable(out, mt) end
        for k, v in pairs(val) do
            out[k] = normalize_prefix_for_digest(v, pfx)
        end
        return out
    end
    return val
end

-- Deterministic ManifestDigest over immutable portable metadata (excludes host-local `prefix`,
-- `installed_at`, `manifest_digest`, and mutable `install_state`, and normalizes store-local
-- `prefix` paths inside `binaries`/`includes`/`libdirs` to `$PREFIX` so ManifestDigest is
-- 100% invariant across Store relocation and cross-host deployment!).
function M.compute_manifest_digest(manifest)
    local pfx = tostring((manifest and manifest.prefix) or ""):gsub("\\", "/"):gsub("/+$", "")
    local clean = {}
    for k, v in pairs(manifest or {}) do
        if k ~= "prefix" and k ~= "installed_at" and k ~= "retired_at" and k ~= "manifest_digest" and k ~= "install_state" then
            clean[tostring(k)] = normalize_prefix_for_digest(v, pfx)
        end
    end
    return util.canonical_hash("gcpkg.manifest.v1", clean)
end

function M.compute_buildset_digest(derivationKey, outputSummaries)
    local sorted = util.empty_array()
    local names = {}
    for _, o in ipairs(outputSummaries or {}) do names[#names + 1] = o end
    table.sort(names, function(a, b) return tostring(a.output_name) < tostring(b.output_name) end)
    for _, o in ipairs(names) do
        sorted[#sorted + 1] = {
            output_name = tostring(o.output_name or "default"),
            output_key = tostring(o.output_key or ""),
            content_digest = tostring(o.content_digest or ""),
            manifest_digest = tostring(o.manifest_digest or ""),
        }
    end
    return util.canonical_hash("gcpkg.buildset.v1", {
        derivation_key = tostring(derivationKey or ""),
        outputs = sorted,
    })
end

function M.immutable_output_ref(manifest)
    if type(manifest) ~= "table" then return nil end
    return {
        output_key = manifest.key,
        expected_content_digest = manifest.content_digest,
        expected_manifest_digest = manifest.manifest_digest,
    }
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
    if sys and type(sys.host_id) == "function" then
        local hid = sys.host_id()
        if type(hid) == "string" and hid ~= "" then
            cachedHostId = hid
            return cachedHostId
        end
    end
    local osName = sys and sys.os and sys.os() or "unknown"
    local archName = sys and sys.arch and sys.arch() or "unknown"
    local u = (sys and sys.uname and sys.uname()) or {}
    local host = u.nodename or u.hostname
                 or (sys and sys.getenv and (sys.getenv("HOSTNAME") or sys.getenv("COMPUTERNAME")))
                 or ""
    local parts = { osName, archName }
    if host ~= "" then parts[#parts + 1] = host end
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

local function parse_manifest_text(st, key, text)
    if not text then return nil end
    local ok, value = pcall(json.decode, text)
    if not ok or type(value) ~= "table" then return nil end
    -- Rebase Store-internal slot prefixes (`<store>/pkg/<key>`) dynamically when a Store is
    -- moved or mounted at another path — applies to BOTH `scope == "store"` artifacts AND
    -- `scope == "system"` thin-wrapper slots (`prefix_rel == "pkg/<key>"`), while preserving
    -- real host targets in `bin_map`/`liveness_paths`/`external_origin` untouched!
    if st and st.pkg then
        local slotKey = tostring(value.key or key)
        local expected = util.join(st.pkg, slotKey)
        local recorded = tostring(value.prefix or "")
        local recSlash = recorded:gsub("\\", "/")
        local isSlotPrefix = (value.scope ~= "system")
            or (value.prefix_rel == ("pkg/" .. slotKey))
            or (recSlash:sub(-(#slotKey + 5)) == ("/pkg/" .. slotKey))
        if isSlotPrefix and recorded ~= "" and recorded ~= expected and fs.isdir(expected) then
            rebase_portable_prefix(value, recorded, expected)
            value.prefix = expected
        end
    end
    if value.scope == "system" then
        -- Register declared external system liveness/bin paths read-only in C++20 FS gate
        -- (strictly conventional system dirs only; NEVER /tmp or /root/.cache!).
        local sys = gcpkg and gcpkg.sys
        if sys and type(sys.fs_gate_allow_read) == "function" then
            local okSb, sb = pcall(require, "gcpkg.sandbox")
            local function allow_sys_read(p)
                if type(p) ~= "string" or p == "" or not util.isabs(p) then return end
                if okSb and sb and (sb.is_forbidden_host_dir(p) or not sb.is_conventional_system_dir(p)) then
                    return
                end
                sys.fs_gate_allow_read(p)
            end
            if type(value.bin_map) == "table" then
                for _, p in pairs(value.bin_map) do allow_sys_read(p) end
            end
            if type(value.liveness_paths) == "table" then
                for _, p in ipairs(value.liveness_paths) do allow_sys_read(p) end
            end
            if type(value.ext_bin) == "string" and value.ext_bin ~= "" then
                allow_sys_read(value.ext_bin)
            end
            if type(value.external_origin) == "string" and value.external_origin ~= "" then
                allow_sys_read(value.external_origin)
            end
        end
    end
    return value
end

function M.read_manifest(st, key)
    return parse_manifest_text(st, key, fs.read(M.manifest_path(st, key)))
end

function M.write_manifest(st, key, manifest)
    assert_writable(st, "write_manifest")
    local target = M.manifest_path(st, key)
    fs.atomic_write(target, json.encode(manifest, true) .. "\n")
end

function M.delete_manifest(st, key)
    assert_writable(st, "delete_manifest")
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
    local keys = M.list_manifests(st)
    local out = {}
    if #keys == 0 then return out end
    if #keys >= 4 and type(fs.read_files) == "function" then
        local fnames = {}
        for i, key in ipairs(keys) do fnames[i] = key .. ".json" end
        local rawMap = fs.read_files(st.manifest, fnames) or {}
        for _, key in ipairs(keys) do
            local m = parse_manifest_text(st, key, rawMap[key .. ".json"])
            if m then
                m.key = m.key or key
                out[key] = m
            end
        end
        return out
    end
    for _, key in ipairs(keys) do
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

-- Durable two-phase Artifact Commit (§8.11 Contract 1 & 6):
--   1. Compute full-tree `content_digest` & `manifest_digest`.
--   2. Detect `Same OutputKey + Same ContentDigest => idempotent reuse` vs
--      `Same OutputKey + Different ContentDigest => E_ARTIFACT_CONTENT_CONFLICT` (never silently clobber!).
--   3. Publish immutable `pkg/<key>` first, then durable `fsync` + atomic `rename` of `manifest/<key>.json`.
function M.commit_staged(st, key, stagePrefix, manifest, opts)
    assert_writable(st, "commit_staged")
    opts = opts or {}
    if type(stagePrefix) ~= "string" or stagePrefix == "" then
        error("E_PATH_BOUNDARY_VIOLATION: commit_staged requires a non-empty stagePrefix inside store root")
    end
    local normStage = paths.norm_parent(stagePrefix)
    local normRoot = paths.norm_parent(st.root)
    local normPkg = paths.norm_parent(st.pkg)
    if not paths.is_inside(normStage, st.root) or normStage == normRoot or normStage == normPkg then
        error("E_PATH_BOUNDARY_VIOLATION: commit_staged stagePrefix '" .. tostring(stagePrefix)
              .. "' must reside strictly inside store root '" .. tostring(st.root) .. "'")
    end
    local finalPrefix = util.join(st.pkg, key)
    rewrite_stage_prefix(manifest, stagePrefix, finalPrefix)
    manifest.key = key
    manifest.prefix = finalPrefix
    manifest.prefix_rel = "pkg/" .. key
    manifest.install_state = "committed"

    -- Compute actual staged tree digest (reuse verified digest only when caller literally just computed it).
    local stagedTreeDigest = (type(opts.verified_tree_digest) == "string" and #opts.verified_tree_digest == 64)
        and opts.verified_tree_digest
        or M.compute_tree_digest(stagePrefix)
    manifest.tree_digest = stagedTreeDigest
    manifest.content_digest = stagedTreeDigest
    manifest.manifest_digest = M.compute_manifest_digest(manifest)

    local existing = M.read_manifest(st, key)
    if existing and existing.install_state ~= "retired" and fs.isdir(finalPrefix) then
        -- AC-024: Short 16-hex prefix collision guard against full 64-hex OutputDigest / DerivationKey!
        if (existing.output_digest and manifest.output_digest and existing.output_digest ~= manifest.output_digest)
           or (existing.derivation_key and manifest.derivation_key and existing.derivation_key ~= manifest.derivation_key)
           or (existing.name and manifest.name and existing.name ~= manifest.name) then
            error("E_SLOT_PREFIX_COLLISION: 16-hex output key '" .. tostring(key)
                  .. "' collided with distinct committed artifact (existing=" .. tostring(existing.output_digest or existing.derivation_key)
                  .. ", new=" .. tostring(manifest.output_digest or manifest.derivation_key) .. ")")
        end
        if not opts.force and existing.content_digest and manifest.content_digest then
            if existing.content_digest == manifest.content_digest then
                if existing.manifest_digest and manifest.manifest_digest
                   and existing.manifest_digest ~= manifest.manifest_digest then
                    error("E_ARTIFACT_CONTENT_CONFLICT: output '" .. tostring(key)
                          .. "' has identical ContentDigest but conflicting ManifestDigest (existing="
                          .. tostring(existing.manifest_digest) .. ", new=" .. tostring(manifest.manifest_digest) .. ")")
                end
                -- Idempotent reuse: remove staging dir and keep existing committed artifact untouched!
                fs.rm(stagePrefix)
                return finalPrefix, existing
            else
                local code = (opts.verify_determinism == true) and "E_NONDETERMINISTIC_BUILD" or "E_ARTIFACT_CONTENT_CONFLICT"
                error(code .. ": output '" .. tostring(key)
                      .. "' already committed with different ContentDigest (existing="
                      .. tostring(existing.content_digest) .. ", new=" .. tostring(manifest.content_digest)
                      .. "); refusing to silently overwrite immutable output")
            end
        end
    end

    local backupPrefix = util.join(st.pkg, ".old-" .. key .. "-" .. tostring(os.time()))
    if fs.isdir(finalPrefix) then
        fs.rename(finalPrefix, backupPrefix)
    end
    local okRen, renErr = fs.rename(stagePrefix, finalPrefix)
    if not okRen then
        if fs.isdir(backupPrefix) then fs.rename(backupPrefix, finalPrefix) end
        error("gcpkg.store: atomic commit failed for " .. tostring(key) .. (renErr and (": " .. tostring(renErr)) or ""))
    end
    M.write_manifest(st, key, manifest)
    if fs.isdir(backupPrefix) then fs.rm(backupPrefix) end
    return finalPrefix, manifest
end

-- Linearized COMMITTED -> RETIRED state transition (§8.11 Contract 6).
function M.retire_artifact(st, key)
    assert_writable(st, "retire_artifact")
    local m = M.read_manifest(st, key)
    if not m then return false end
    m.install_state = "retired"
    m.retired_at = os.time()
    M.write_manifest(st, key, m)
    return true
end

-------------------------------------------------------------------------------
-- Append-Only Provenance, Derivations, Operation Commit Transactions,
-- ExplicitInstallRoots, and per-host HostBindings (§8.11 #1/#5/#6/#8)
-------------------------------------------------------------------------------
function M.write_derivation(st, derivationKey, record)
    if not st or not st.derivations or not derivationKey then return nil end
    local p = util.join(st.derivations, M.sanitize_key(derivationKey) .. ".json")
    if not fs.isfile(p) then
        fs.atomic_write(p, json.encode(record, true) .. "\n")
    end
    return p
end

function M.append_provenance(st, derivationKey, buildRecord)
    if not st or not st.provenance or not derivationKey then return nil end
    local dir = util.join(st.provenance, M.sanitize_key(derivationKey))
    fs.mkdirs(dir)
    local buildId = tostring(buildRecord.build_id or ("bld-" .. tostring(os.time()) .. "-" .. tostring(math.random(100000, 999999))))
    buildRecord.build_id = buildId
    local p = util.join(dir, M.sanitize_key(buildId) .. ".json")
    fs.atomic_write(p, json.encode(buildRecord, true) .. "\n")
    return buildId, p
end

function M.read_provenance(st, derivationKey)
    local out = {}
    if not st or not st.provenance or not derivationKey then return out end
    local dir = util.join(st.provenance, M.sanitize_key(derivationKey))
    if not fs.isdir(dir) then return out end
    for _, fname in ipairs(util.sorted_list(fs.listdir(dir) or {})) do
        if fname:match("%.json$") then
            local ok, rec = pcall(json.decode, fs.read(util.join(dir, fname)) or "")
            if ok and type(rec) == "table" then out[#out + 1] = rec end
        end
    end
    return out
end

function M.begin_transaction(st, intent)
    assert_writable(st, "begin_transaction")
    local sys = gcpkg and gcpkg.sys
    local pid = (sys and sys.pid) and sys.pid() or 0
    local pidStart = (pid > 0 and sys and type(sys.pid_start_time) == "function") and sys.pid_start_time(pid) or nil
    local txId = "tx-" .. tostring(os.time()) .. "-" .. tostring(pid)
                 .. "-" .. tostring(math.random(100000, 999999))
    local tx = {
        tx_id = txId,
        id = txId,
        pid = pid > 0 and pid or nil,
        pid_start_time = pidStart,
        host_id = M.host_id(),
        state = "preparing", -- preparing -> publishing -> committed | aborted
        intent = intent or {},
        planned = {},
        published = {},
        pending_roots = {},
        pending_bindings = {},
        external_effects = {},
        started_at = os.time(),
    }
    if st and st.transactions then
        fs.atomic_write(util.join(st.transactions, txId .. ".json"), json.encode(tx, true) .. "\n")
    end
    return tx
end

function M.update_transaction(st, tx)
    assert_writable(st, "update_transaction")
    if not st or not st.transactions or not tx or not tx.tx_id then return end
    tx.updated_at = os.time()
    fs.atomic_write(util.join(st.transactions, tx.tx_id .. ".json"), json.encode(tx, true) .. "\n")
end

-- Mark an in-flight Operation Commit transaction aborted (preparing -> aborted).
function M.abort_transaction(st, tx, errMsg)
    assert_writable(st, "abort_transaction")
    if not st or not tx then return end
    tx.state = "aborted"
    tx.aborted_at = os.time()
    if errMsg ~= nil then tx.error = tostring(errMsg) end
    M.update_transaction(st, tx)
end

-- Monotonic Operation Commit (§8.11 Contract 6):
--   1. Persist `preparing -> publishing` BEFORE mutating roots/pins/bindings so crash recovery
--      can distinguish pre-publish failure from idempotent forward-replay of pending_roots/bindings.
--   2. Publish explicit roots, initial active pins, and host bindings.
--   3. Persist `publishing -> committed` and clean per-transaction work directory.
function M.commit_transaction(st, tx)
    assert_writable(st, "commit_transaction")
    if not st or not tx then return end
    tx.state = "publishing"
    tx.publishing_at = os.time()
    M.update_transaction(st, tx)
    local activeSlots = M.read_active_slots(st)
    local allM = M.all_manifests(st)
    for _, rootEntry in ipairs(tx.pending_roots or {}) do
        if type(rootEntry) == "table" and rootEntry.key then
            M.add_explicit_root(st, rootEntry.key, rootEntry.intent or "runtime", rootEntry.port)
            -- Boundary #37 (Installed ≠ Active): initialize `store-active.yaml` on FIRST explicit
            -- plugin install so later transitive installs of newer versions NEVER silently hijack CLI!
            local m = allM[rootEntry.key]
            if m and type(m.plugin_entry) == "string" and m.plugin_entry ~= "" and m.name then
                local existingPin = activeSlots[m.name]
                if not existingPin or not allM[existingPin] then
                    activeSlots[m.name] = rootEntry.key
                    M.set_active_slot(st, m.name, rootEntry.key)
                end
            end
        end
    end
    for _, bEntry in ipairs(tx.pending_bindings or {}) do
        if type(bEntry) == "table" and bEntry.host_id and bEntry.contract_hash then
            M.write_host_binding(st, bEntry.host_id, bEntry.contract_hash, bEntry.record)
        end
    end
    tx.state = "committed"
    tx.committed_at = os.time()
    M.update_transaction(st, tx)
    -- Clean per-transaction work directory if present.
    if st.work and tx.tx_id then
        local wdir = util.join(st.work, tx.tx_id)
        if fs.isdir(wdir) then fs.rm(wdir) end
    end
end

function M.explicit_roots_path(st)
    return util.join(st.roots or util.join(st.state, "roots"), "explicit.json")
end

-- Returns `{}` only when `explicit.json` does not exist yet; throws `E_STORE_METADATA_CORRUPT`
-- on corrupt JSON (pass `{ allow_corrupt = true }` for diagnostic readers).
function M.read_explicit_roots(st, opts)
    return decode_store_metadata(M.explicit_roots_path(st), decode_json_file, opts)
end

function M.add_explicit_root(st, key, intent, portName)
    assert_writable(st, "add_explicit_root")
    local doc = M.read_explicit_roots(st)
    doc[tostring(key)] = {
        key = tostring(key),
        port = portName,
        intent = tostring(intent or "runtime"), -- "runtime" | "development" | "sdk"
        added_at = os.time(),
    }
    fs.atomic_write(M.explicit_roots_path(st), json.encode(doc, true) .. "\n")
    return doc
end

function M.remove_explicit_root(st, key)
    assert_writable(st, "remove_explicit_root")
    local doc = M.read_explicit_roots(st)
    if doc[tostring(key)] ~= nil then
        doc[tostring(key)] = nil
        fs.atomic_write(M.explicit_roots_path(st), json.encode(doc, true) .. "\n")
        return true
    end
    return false
end

function M.host_bindings_path(st, hostId)
    return util.join(st.bindings or util.join(st.state, "bindings"), M.sanitize_key(hostId or M.host_id()) .. ".json")
end

-- Returns `{}` only when host binding file does not exist yet; throws `E_STORE_METADATA_CORRUPT`
-- on corrupt JSON (pass `{ allow_corrupt = true }` for diagnostic readers).
function M.read_host_bindings(st, hostId, opts)
    return decode_store_metadata(M.host_bindings_path(st, hostId), decode_json_file, opts)
end

function M.write_host_binding(st, hostId, contractHash, record)
    assert_writable(st, "write_host_binding")
    local doc = M.read_host_bindings(st, hostId)
    doc[tostring(contractHash)] = record
    fs.atomic_write(M.host_bindings_path(st, hostId), json.encode(doc, true) .. "\n")
    return doc
end

-- Collect ALL bound output keys across ALL hosts recorded in `.gcpkg/bindings/` so GC on host A
-- preserves HostBindings registered by host B on shared Stores (§8.11 Contract 8).
-- Throws `E_STORE_METADATA_CORRUPT` if any binding file is corrupt (prevents GC from deleting
-- another host's active bindings!).
function M.all_host_binding_keys(st, opts)
    local out = {}
    local bdir = st and (st.bindings or util.join(st.state, "bindings")) or nil
    if not bdir or not fs.isdir(bdir) then return out end
    for _, fname in ipairs(fs.listdir(bdir) or {}) do
        if fname:match("%.json$") then
            local doc = decode_store_metadata(util.join(bdir, fname), decode_json_file, opts)
            if type(doc) == "table" then
                for _, rec in pairs(doc) do
                    if type(rec) == "table" then
                        if rec.provider_key then out[tostring(rec.provider_key)] = true end
                        if rec.resolved_system_key then out[tostring(rec.resolved_system_key)] = true end
                    end
                end
            end
        end
    end
    return out
end

-- Top-level Store CLI / `@store:<scheme>` active slot pinning (Boundary #37).
function M.active_slots_path(st)
    return util.join(st.state, "store-active.yaml")
end

-- Returns `{}` only when `store-active.yaml` does not exist yet; throws `E_STORE_METADATA_CORRUPT`
-- on corrupt YAML (pass `{ allow_corrupt = true }` for diagnostic readers).
function M.read_active_slots(st, opts)
    return decode_store_metadata(M.active_slots_path(st), yaml.parse_file, opts)
end

function M.set_active_slot(st, slotName, manifestKey)
    assert_writable(st, "set_active_slot")
    local doc = M.read_active_slots(st)
    doc[tostring(slotName)] = manifestKey
    fs.atomic_write(M.active_slots_path(st), json.encode(doc, true) .. "\n")
    return doc
end

-- Remove every active slot pin referencing `manifestKey` from `store-active.yaml`.
function M.unpin_key(st, manifestKey, dryRun)
    if not dryRun then assert_writable(st, "unpin_key") end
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
            fs.atomic_write(M.active_slots_path(st), json.encode(doc, true) .. "\n")
        end
    end
    return removed
end

-- Prune any dangling pins in `store-active.yaml` whose manifest no longer exists.
function M.prune_dangling_pins(st, allManifests, dryRun)
    if not dryRun then assert_writable(st, "prune_dangling_pins") end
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
            fs.atomic_write(M.active_slots_path(st), json.encode(doc, true) .. "\n")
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
                struct_size = m.native_plugin.struct_size,
                rpc_struct_size = m.native_plugin.rpc_struct_size,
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
        fs.atomic_write(idxPath, json.encode({ schema = 2, by_key = byKey }, true) .. "\n")
    end
    return byKey
end

-- Cleanly purge ALL store artifacts owned by a single slot key (strictly bounded inside `st.root`).
-- Linearized visibility order (§8.11 Contract 6):
--   1. Retire & delete `manifest/<key>.json` FIRST (atomic visibility cut-off so no reader ever
--      observes a manifest pointing to a partially deleted `pkg/`!).
--   2. Remove `pkg/<key>`, `src/<key>`, `build/<key>`, `compdb`, `logs`, explicit root entry.
--   3. NEVER remove `.gcpkg/locks/<key>.lock` (prevents POSIX flock inode race!).
function M.clean_slot_artifacts(st, key, manifest, opts)
    opts = opts or {}
    if not opts.dry_run then assert_writable(st, "clean_slot_artifacts") end
    local cleaned = {}
    local seen = {}
    local function remove_path(p)
        if not p or p == "" then return end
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

    if not opts.dry_run then
        M.retire_artifact(st, key)
        M.remove_explicit_root(st, key)
    end
    -- Step 1: Delete manifest FIRST so concurrent readers immediately stop seeing this output!
    remove_path(M.manifest_path(st, key))
    -- Step 2: Now remove physical payload & build directories.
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

    local unpinned = M.unpin_key(st, key, opts.dry_run)
    return cleaned, unpinned
end

-- Active run leases for GC & uninstall protection (Boundary #59, PID-reuse & cross-host hardened).
function M.write_lease(st, leaseId, payload)
    assert_writable(st, "write_lease")
    local p = util.join(st.leases, M.sanitize_key(leaseId) .. ".json")
    local rec = util.deepcopy(payload or {})
    local sys = gcpkg and gcpkg.sys
    local now = os.time()
    rec.host_id = rec.host_id or M.host_id()
    rec.heartbeat_at = rec.heartbeat_at or now
    rec.expires_at = rec.expires_at or (now + 3600)
    if not rec.pid and sys and sys.pid then
        rec.pid = sys.pid()
    end
    if rec.pid and sys and type(sys.pid_start_time) == "function" then
        rec.pid_start_time = sys.pid_start_time(rec.pid)
    end
    fs.atomic_write(p, json.encode(rec, true) .. "\n")
    return p
end

function M.remove_lease(st, leaseId)
    assert_writable(st, "remove_lease")
    local p = util.join(st.leases, M.sanitize_key(leaseId) .. ".json")
    if fs.isfile(p) then fs.rm(p) end
end

local function lease_is_alive(doc)
    if type(doc) ~= "table" then return false end
    local curHost = M.host_id()
    -- Cross-host shared Store protection (#59/#85): NEVER probe a foreign host's PID against local OS!
    if doc.host_id and doc.host_id ~= "" and doc.host_id ~= curHost then
        local exp = tonumber(doc.expires_at)
        if exp and exp > 0 then
            return os.time() < exp
        end
        return true -- conservative: assume alive if foreign host lease has no expiry
    end
    local pid = tonumber(doc.pid)
    local sys = gcpkg and gcpkg.sys
    if pid and pid > 0 and sys and type(sys.pid_alive) == "function" then
        if sys.pid_alive(pid) ~= true then return false end
        local recordedStart = tonumber(doc.pid_start_time) or 0
        if recordedStart > 0 and type(sys.pid_start_time) == "function" then
            local curStart = tonumber(sys.pid_start_time(pid)) or 0
            if curStart > 0 and curStart ~= recordedStart then
                return false  -- PID was recycled by the OS!
            end
        end
        return true
    end
    local exp = tonumber(doc.expires_at)
    if exp and exp > 0 then
        return os.time() < exp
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
    if not dryRun then assert_writable(st, "prune_stale_leases") end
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
    if type(prov.parse_target) == "function" then
        local t = prov.parse_target(parsed.raw or parsed.uri)
        if type(t) == "table" and type(t.path) == "string" and t.path ~= "" then
            local safety = require("gcpkg.safety")
            safety.validate_remote_store_path(t.path, {
                allow_rpc_root = (parsed.scheme == "ws" or parsed.scheme == "wss"),
            })
            parsed.path = t.path
            parsed.host = parsed.host or t.host
            parsed.port = parsed.port or t.port
        end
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
