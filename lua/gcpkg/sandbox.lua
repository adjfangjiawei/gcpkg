-- gcpkg.sandbox -- Sealed Lua `_ENV` & capability-gated permission enforcement
-- (Boundaries #69 & #74).
--
-- Microkernel invariant:
--   `gcpkg.sys` is NEVER exposed inside the `_ENV` of any port's `build.lua`,
--   `plugin.lua`, `use.lua`, or `run.lua`. Every port/plugin script executes
--   inside a fresh sealed `_ENV` and interacts with the outside world strictly
--   through its dependency-scoped, permission-checked `ctx` / `scope` handle.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local paths = require("gcpkg.paths")
local safety = require("gcpkg.safety")
local log = require("gcpkg.log")
local sys = gcpkg.sys

local M = {}

-- Permanently banned host directories: NEVER accessible by gcpkg and NEVER requestable
-- by any port or plugin (even channels or store policy!).
local FORBIDDEN_UNREQUESTABLE_DIRS = {
    "/tmp",
    "/var/tmp",
    "/root/.cache",
}

-- Conventional system installation & OS metadata directories: the ONLY external directories
-- outside `--store` that a port or plugin is permitted to request in `permissions.fs_read`/`fs_write`.
local CONVENTIONAL_SYSTEM_INSTALL_DIRS = {
    "/usr",
    "/opt",
    "/lib",
    "/lib64",
    "/libexec",
    "/bin",
    "/sbin",
    "/etc",
    "/var/lib",
    "/var/cache",
    "/proc",
    "/sys",
    "/system",
    "/vendor",
    "/system/library",
    "/library",
    "/applications",
    "c:/program files",
    "c:/program files (x86)",
    "c:/windows",
    "c:/programdata",
}
M.CONVENTIONAL_SYSTEM_INSTALL_DIRS = CONVENTIONAL_SYSTEM_INSTALL_DIRS

local _hostDirWarned = {}
local _hostDirAccessLog = {}
local _registeredFsGateRead = {}
local _registeredFsGateWrite = {}

local function norm_path_lexical(p)
    if type(p) ~= "string" or p == "" then return "" end
    local s = p:gsub("\\", "/"):gsub("/+", "/")
    local isAbs = (s:sub(1, 1) == "/")
    local drive = s:match("^([A-Za-z]:)/")
    local segs = {}
    local rest = drive and s:sub(4) or (isAbs and s:sub(2) or s)
    for seg in rest:gmatch("[^/]+") do
        if seg == ".." then
            if #segs > 0 then segs[#segs] = nil end
        elseif seg ~= "." and seg ~= "" then
            segs[#segs + 1] = seg
        end
    end
    local out
    if drive then
        out = drive .. "/" .. table.concat(segs, "/")
    elseif isAbs then
        out = "/" .. table.concat(segs, "/")
    else
        out = table.concat(segs, "/")
    end
    if #out > 1 and out:sub(-1) == "/" and not out:match("^[A-Za-z]:/$") then
        out = out:sub(1, -2)
    end
    return out
end

local function matches_prefix_list(lowPath, prefixes)
    for _, pref in ipairs(prefixes) do
        if lowPath == pref or util.startswith(lowPath, pref .. "/") then
            return true, pref
        end
    end
    return false, nil
end

local function is_forbidden_lexical(p)
    if type(p) ~= "string" or p == "" then return false end
    local low = norm_path_lexical(p):lower()
    return matches_prefix_list(low, FORBIDDEN_UNREQUESTABLE_DIRS)
end

function M.is_forbidden_host_dir(p)
    if type(p) ~= "string" or p == "" then return false end
    if is_forbidden_lexical(p) then
        return true
    end
    -- Also check canonical target if path exists on disk (blocks symlink into /tmp or /root/.cache).
    if sys and type(sys.realpath) == "function" then
        local ok, can = pcall(sys.realpath, p)
        if ok and type(can) == "string" and can ~= "" then
            if is_forbidden_lexical(can) then
                return true
            end
        end
    end
    return false
end

function M.is_conventional_system_dir(p)
    if type(p) ~= "string" or p == "" then return false end
    if M.is_forbidden_host_dir(p) then return false end
    local norm = norm_path_lexical(p)
    local low = norm:lower()
    -- Bare root "/" or "c:/" is NEVER an acceptable permission target!
    if low == "/" or low == "" or low == "c:" or low == "c:/" then return false end
    local ok = matches_prefix_list(low, CONVENTIONAL_SYSTEM_INSTALL_DIRS)
    return ok == true
end

function M.classify_external_dir_risk(action, targetPath, opts)
    opts = opts or {}
    local low = norm_path_lexical(tostring(targetPath or "")):lower()
    if action == "HOST_MUTATE" then
        return "CRITICAL", "port declares host_mutate=true (may modify host OS packages/files)"
    end
    if action == "WRITE" then
        if low == "/etc" or util.startswith(low, "/etc/")
           or low == "/usr/bin" or util.startswith(low, "/usr/bin/")
           or low == "/usr/lib" or util.startswith(low, "/usr/lib/")
           or low == "/lib" or util.startswith(low, "/lib/")
           or low == "/lib64" or util.startswith(low, "/lib64/")
           or low == "/bin" or util.startswith(low, "/bin/")
           or low == "/sbin" or util.startswith(low, "/sbin/")
           or util.startswith(low, "c:/windows") then
            return "CRITICAL", "requests WRITE access to core OS system directory"
        end
        return "HIGH", "requests WRITE access to conventional system installation directory outside --store"
    end
    if targetPath == "*" then
        return "MEDIUM", "authorized external channel requests READ discovery across conventional system installation directories"
    end
    if low == "/etc/os-release" or util.startswith(low, "/proc/") or low == "/proc"
       or util.startswith(low, "/sys/") or low == "/sys" then
        return "LOW", "read-only OS/hardware metadata probe"
    end
    return "MEDIUM", "requests READ access to conventional system installation directory outside --store"
end

function M.get_host_dir_access_warnings()
    return _hostDirAccessLog
end

function M.clear_host_dir_access_warnings()
    _hostDirWarned = {}
    _hostDirAccessLog = {}
end

local function warn_external_dir_access(ownerId, action, targetPath, opts)
    local risk, reason = M.classify_external_dir_risk(action, targetPath, opts)
    local who = (ownerId and ownerId ~= "") and ownerId or "<unknown-port>"
    local dedupKey = who .. "|" .. tostring(action) .. "|" .. tostring(targetPath) .. "|" .. risk
    if _hostDirWarned[dedupKey] then return risk end
    _hostDirWarned[dedupKey] = true
    _hostDirAccessLog[#_hostDirAccessLog + 1] = {
        port = who,
        action = action,
        path = tostring(targetPath),
        risk = risk,
        reason = reason,
    }
    log.warn(string.format(
        "[HOST-DIR-ACCESS] risk=%s | port '%s' intends %s access to system directory '%s' (%s)",
        risk, who, tostring(action), tostring(targetPath), reason
    ))
    return risk
end

local function is_inside_store_if_configured(p)
    if not paths.configured then return false end
    local ok, inside = pcall(paths.is_inside, p, paths.store_root())
    return ok and inside == true
end

-- Registered secret values to redact from logs and process output.
local _secretValues = {}

function M.register_secret_redaction(val)
    if type(val) == "string" and #val >= 4 then
        _secretValues[val] = true
    end
end

function M.redact_secrets(text)
    local s = tostring(text or "")
    s = s:gsub("([%w][%w+%.%-]*://)[^/%s]+@", "%1***@")
    for sec in pairs(_secretValues) do
        local esc = sec:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
        s = s:gsub(esc, "***")
    end
    return s
end

-- Pure stateless microkernel helpers safe to `require` inside any sealed port/plugin.
-- NOTE: `gcpkg.yaml` is wrapped to expose ONLY in-memory `parse(text)` (NEVER `parse_file`
-- which would bypass `make_fs_proxy` read_roots — Boundary #69!).
local _rawYaml = require("gcpkg.yaml")
local SAFE_YAML = {
    parse = function(text) return _rawYaml.parse(text) end,
}
local _safeFeaturesCache = nil
local function get_safe_features()
    if not _safeFeaturesCache then
        local raw = require("gcpkg.features")
        _safeFeaturesCache = {
            eval_when = raw.eval_when,
            eval_when_3val = raw.eval_when_3val,
            eval_when_feasible = raw.eval_when_feasible,
            parse_capability = raw.parse_capability,
            is_capability = raw.is_capability,
            normalize_provides = raw.normalize_provides,
            capability_satisfies = raw.capability_satisfies,
            parse_dep_spec = raw.parse_dep_spec,
        }
    end
    return _safeFeaturesCache
end

local SAFE_MODULES = {
    ["gcpkg.util"] = true,
    ["gcpkg.json"] = true,
    ["gcpkg.version"] = true,
    ["gcpkg.log"] = true,
    ["gcpkg.abi"] = true,
}

local function check_canon_in_list(normP, allowedRoots, canonCache)
    for _, r in ipairs(allowedRoots or {}) do
        if type(r) == "string" and r ~= "" then
            local canonR = canonCache and canonCache[r]
            if not canonR then
                canonR = paths.norm(r)
                if canonCache then canonCache[r] = canonR end
            end
            if paths.within_canon(normP, canonR) then
                return true
            end
        end
    end
    return false
end

local function check_path_list(targetPath, allowedRoots, canonCache)
    return check_canon_in_list(paths.norm(targetPath), allowedRoots, canonCache)
end

-- Isolation strictness lattice (§8.11 Contract 9: strongest lower bound wins)
local ISOLATION_RANK = {
    in_process = 1,
    subprocess = 2,
    sandboxed = 3,
    sandboxed_strict = 4,
}
local RANK_TO_ISOLATION = { "in_process", "subprocess", "sandboxed", "sandboxed_strict" }

local function intersect_lists(a, b)
    if a == nil then return b end
    if b == nil then return a end
    if a == "*" then return b end
    if b == "*" then return a end
    if type(a) ~= "table" or type(b) ~= "table" then return {} end
    local setB = {}
    for _, v in ipairs(b) do setB[tostring(v)] = true end
    local out = {}
    for _, v in ipairs(a) do
        local s = tostring(v)
        if setB[s] or setB["*"] then out[#out + 1] = s end
    end
    return out
end

local function min_positive(a, b)
    a = tonumber(a) or 0
    b = tonumber(b) or 0
    if a <= 0 then return b end
    if b <= 0 then return a end
    return a < b and a or b
end

-- Synthesize EffectivePermissions = Requested ∩ StorePolicy ∩ UserGrant (§8.11 Contract 9, Boundary #87):
--   - Allow-sets: intersection (never amplifies!)
--   - Isolation: strongest lower bound (`max` rank across layers)
--   - Resource limits: strictest cap (`min` positive across layers)
--   - Strict Least-Privilege Hardening (Boundary #87):
--       * `host.hardware.probe` / `host.discovery.read` / `host.package.query` NEVER grant
--         `unrestricted_read` or `allow_external_symlink`!
--       * `fs_read: "*"` is ONLY allowed for authorized `plugins/channels/*` external providers
--         or when explicitly permitted by `storePolicy.allow_wildcard_fs_read == true`
--         (otherwise throws `E_PERMISSION_DENIED`).
--       * `allow_external_symlink` requires explicit `req.allow_external_symlink == true`
--         and `pol.allow_external_symlink ~= false`.
function M.synthesize_permissions(requested, storePolicy, userGrant, meta)
    local req = type(requested) == "table" and requested or {}
    local pol = type(storePolicy) == "table" and storePolicy or {}
    local usr = type(userGrant) == "table" and userGrant or {}
    meta = type(meta) == "table" and meta or {}
    local ownerId = tostring(meta.owner_id or req._owner_id or "")
    local isAuthorizedChannel = util.startswith(ownerId, "plugins/channels/")
        or (ownerId == "plugins/channels")

    local function bool_cap(field, defaultPol, defaultUsr)
        local r = (req[field] == true)
        local pVal = pol[field]
        if pVal == nil then pVal = pol["allow_" .. field] end
        local p = (pVal == nil) and defaultPol or (pVal == true)
        local uVal = usr[field]
        if uVal == nil then uVal = usr["allow_" .. field] end
        local u = (uVal == nil) and defaultUsr or (uVal == true)
        return r and p and u
    end

    local effExec = (req.exec ~= false) and (pol.exec ~= false) and (pol.allow_exec ~= false) and (usr.exec ~= false)
    local effNet = bool_cap("net", true, true)
    local effHostMut = bool_cap("host_mutate", true, false)

    local effFsRead = req.fs_read
    if pol.fs_read ~= nil then effFsRead = intersect_lists(effFsRead, pol.fs_read) end
    if usr.fs_read ~= nil then effFsRead = intersect_lists(effFsRead, usr.fs_read) end

    local effFsWrite = req.fs_write
    if pol.fs_write ~= nil then effFsWrite = intersect_lists(effFsWrite, pol.fs_write) end
    if usr.fs_write ~= nil then effFsWrite = intersect_lists(effFsWrite, usr.fs_write) end

    local effHostCaps = req.host_caps or {}
    if pol.host_caps ~= nil then effHostCaps = intersect_lists(effHostCaps, pol.host_caps) end
    if usr.host_caps ~= nil then effHostCaps = intersect_lists(effHostCaps, usr.host_caps) end

    local effSecrets = req.secrets or {}
    if pol.secrets ~= nil then effSecrets = intersect_lists(effSecrets, pol.secrets) end
    if usr.secrets ~= nil then effSecrets = intersect_lists(effSecrets, usr.secrets) end

    local effEnvRead = req.env_read
    if pol.env_read ~= nil then effEnvRead = intersect_lists(effEnvRead, pol.env_read) end
    if usr.env_read ~= nil then effEnvRead = intersect_lists(effEnvRead, usr.env_read) end

    -- Isolation lower bound: strongest requirement wins!
    local isoRank = math.max(
        ISOLATION_RANK[req.isolation] or 0,
        ISOLATION_RANK[pol.min_isolation or pol.isolation] or 0,
        ISOLATION_RANK[usr.min_isolation or usr.isolation] or 0
    )
    local effIso = isoRank > 0 and RANK_TO_ISOLATION[isoRank] or nil

    -- Resource limits: strictest cap wins!
    local reqL = type(req.limits) == "table" and req.limits or {}
    local polL = type(pol.limits) == "table" and pol.limits or {}
    local usrL = type(usr.limits) == "table" and usr.limits or {}
    local reqMem = reqL.memory_mb or req.max_memory_mb
    local polMem = polL.memory_mb or pol.max_memory_mb
    local usrMem = usrL.memory_mb or usr.max_memory_mb
    local effLimits = {
        memory_mb = min_positive(min_positive(reqMem, polMem), usrMem),
        cpu_seconds = min_positive(min_positive(reqL.cpu_seconds, polL.cpu_seconds), usrL.cpu_seconds),
        max_fds = min_positive(min_positive(reqL.max_fds, polL.max_fds), usrL.max_fds),
        max_pids = min_positive(min_positive(reqL.max_pids, polL.max_pids), usrL.max_pids),
    }
    if effLimits.memory_mb == 0 and effLimits.cpu_seconds == 0
       and effLimits.max_fds == 0 and effLimits.max_pids == 0 then
        effLimits = nil
    end

    -- Enforce wildcard `fs_read: "*"` gate (Boundary #87):
    -- Non-channel ports/plugins CANNOT silently claim blanket host filesystem read!
    local allowWildcardRead = (pol.allow_wildcard_fs_read == true) or isAuthorizedChannel
    if effFsRead == "*" and not allowWildcardRead then
        error("E_PERMISSION_DENIED: port '" .. (ownerId ~= "" and ownerId or "<unknown>")
              .. "' requested blanket fs_read='*', which is restricted to authorized plugins/channels/* "
              .. "(declare narrow explicit read-only paths instead, or set policy.allow_wildcard_fs_read=true)")
    end
    if effFsWrite == "*" and pol.allow_wildcard_fs_write ~= true then
        error("E_PERMISSION_DENIED: port '" .. (ownerId ~= "" and ownerId or "<unknown>")
              .. "' requested blanket fs_write='*', which is forbidden by microkernel least-privilege policy")
    end

    -- Enforce permanent `/tmp`, `/var/tmp`, `/root/.cache` ban + conventional-system-dir-only rule
    -- + explicit risk-graded `[HOST-DIR-ACCESS]` warning logs + C++20 FS gate registration!
    local function validate_and_register_external_dirs(list, action)
        if type(list) ~= "table" then return end
        for _, rawP in ipairs(list) do
            local p = tostring(rawP or "")
            if p ~= "" then
                if M.is_forbidden_host_dir(p) then
                    error("E_FORBIDDEN_HOST_DIR: port '" .. (ownerId ~= "" and ownerId or "<unknown>")
                          .. "' attempted to request permanently banned directory '" .. p
                          .. "' (/tmp, /var/tmp, and /root/.cache can NEVER be accessed or requested)")
                end
                if safety.is_forbidden_sensitive_path and safety.is_forbidden_sensitive_path(p) then
                    error("E_UNSAFE_OPERATION_BLOCKED: port '" .. (ownerId ~= "" and ownerId or "<unknown>")
                          .. "' attempted to request sensitive credential/kernel/device path '" .. p .. "'")
                end
                if not is_inside_store_if_configured(p) then
                    if not M.is_conventional_system_dir(p) then
                        error("E_PERMISSION_DENIED: port '" .. (ownerId ~= "" and ownerId or "<unknown>")
                              .. "' requested non-system external directory '" .. p
                              .. "' (external directory permissions may ONLY target conventional system installation directories)")
                    end
                    local low = norm_path_lexical(p):lower()
                    if action == "WRITE" and (low == "/proc" or util.startswith(low, "/proc/")
                       or low == "/sys" or util.startswith(low, "/sys/")) then
                        error("E_PERMISSION_DENIED: port '" .. (ownerId ~= "" and ownerId or "<unknown>")
                              .. "' cannot request WRITE access to read-only kernel pseudo-FS '" .. p .. "'")
                    end
                    warn_external_dir_access(ownerId, action, p)
                    if sys then
                        if action == "WRITE" and type(sys.fs_gate_allow_write) == "function" then
                            if not _registeredFsGateWrite[p] then
                                sys.fs_gate_allow_write(p)
                                _registeredFsGateWrite[p] = true
                                _registeredFsGateRead[p] = true
                            end
                        elseif type(sys.fs_gate_allow_read) == "function" then
                            if not _registeredFsGateRead[p] then
                                sys.fs_gate_allow_read(p)
                                _registeredFsGateRead[p] = true
                            end
                        end
                    end
                end
            end
        end
    end

    -- Validate raw requested paths FIRST so even if policy intersects them away, requesting /tmp or /root/.cache STILL fails!
    if type(req.fs_read) == "table" then validate_and_register_external_dirs(req.fs_read, "READ") end
    if type(req.fs_write) == "table" then validate_and_register_external_dirs(req.fs_write, "WRITE") end
    if type(effFsRead) == "table" and effFsRead ~= req.fs_read then validate_and_register_external_dirs(effFsRead, "READ") end
    if type(effFsWrite) == "table" and effFsWrite ~= req.fs_write then validate_and_register_external_dirs(effFsWrite, "WRITE") end

    if effFsRead == "*" and allowWildcardRead then
        warn_external_dir_access(ownerId, "READ", "*")
        if sys and type(sys.fs_gate_allow_read) == "function" then
            for _, sysDir in ipairs(CONVENTIONAL_SYSTEM_INSTALL_DIRS) do
                if (not sysDir:match("^c:") or (sys.os and sys.os() == "windows")) and not _registeredFsGateRead[sysDir] then
                    sys.fs_gate_allow_read(sysDir)
                    _registeredFsGateRead[sysDir] = true
                end
            end
        end
    end
    if effHostMut == true then
        warn_external_dir_access(ownerId, "HOST_MUTATE", "<system>")
    end

    -- SECURITY (Boundary #87): NEVER let `host.hardware.probe` / `host.discovery.read`
    -- implicitly escalate to `unrestricted_read` or `allow_external_symlink`!
    local allowExtSymlink = (req.allow_external_symlink == true and pol.allow_external_symlink ~= false)
                            or (effHostMut == true and pol.allow_external_symlink ~= false)
    local allowStoreCfgRead = (req.store_config_read == true) and (pol.store_config_read ~= false)

    return {
        exec = effExec,
        net = effNet,
        host_mutate = effHostMut,
        fs_read = effFsRead,
        fs_write = effFsWrite,
        host_caps = effHostCaps,
        secrets = effSecrets,
        env_read = effEnvRead,
        isolation = effIso,
        limits = effLimits,
        is_authorized_channel = isAuthorizedChannel,
        allow_external_symlink = allowExtSymlink,
        store_config_read = allowStoreCfgRead,
        unrestricted_read = (effFsRead == "*") and allowWildcardRead,
    }
end

-- Prevent privilege escalation through controlled delegation (§8.11 Contract 9):
-- a delegated child's effective permissions MUST NOT exceed the parent's effective permissions.
function M.assert_no_escalation(parentEff, childEff, ownerId)
    parentEff = type(parentEff) == "table" and parentEff or {}
    childEff = type(childEff) == "table" and childEff or {}
    if childEff.exec == true and parentEff.exec == false then
        error("E_PERMISSION_ESCALATION: delegated '" .. tostring(ownerId or "child") .. "' cannot gain exec=true")
    end
    if childEff.net == true and parentEff.net ~= true then
        error("E_PERMISSION_ESCALATION: delegated '" .. tostring(ownerId or "child") .. "' cannot gain net=true")
    end
    if childEff.host_mutate == true and parentEff.host_mutate ~= true then
        error("E_PERMISSION_ESCALATION: delegated '" .. tostring(ownerId or "child") .. "' cannot gain host_mutate=true")
    end
    local pRank = ISOLATION_RANK[parentEff.isolation] or 0
    local cRank = ISOLATION_RANK[childEff.isolation] or 0
    if pRank > 0 and cRank < pRank then
        error("E_PERMISSION_ESCALATION: delegated '" .. tostring(ownerId or "child")
              .. "' weakened isolation (" .. tostring(childEff.isolation) .. " < " .. tostring(parentEff.isolation) .. ")")
    end
    return true
end

-- Check whether a policy-allowed capability still requires explicit user grant (§8.11 Contract 9).
function M.require_grant(reqPerms, polPerms, usrGrant, capName, ownerId)
    reqPerms = type(reqPerms) == "table" and reqPerms or {}
    polPerms = type(polPerms) == "table" and polPerms or {}
    usrGrant = type(usrGrant) == "table" and usrGrant or {}
    if reqPerms[capName] == true and polPerms[capName] ~= false and usrGrant[capName] ~= true then
        error("E_PERMISSION_GRANT_REQUIRED: '" .. tostring(ownerId or "port")
              .. "' requires explicit user grant for capability '" .. tostring(capName) .. "'")
    end
    return true
end

-- Verify TrustedMechanismProvider (§8.11 Contract 9):
--   Installed ∧ IntegrityVerified ∧ ExplicitlyTrustedForRole ∧ RuntimeCompatible ∧ PolicyAccepted
--   plus recursive verification of its entire runtime execution dependency closure!
function M.verify_trusted_mechanism(manifest, role, storePolicy, allManifests, opts)
    opts = type(opts) == "table" and opts or {}
    if type(manifest) ~= "table" or not manifest.key then
        return false, "E_PERMISSION_DENIED: mechanism provider for role '" .. tostring(role) .. "' is not installed"
    end
    local pol = type(storePolicy) == "table" and storePolicy or {}
    local trustedByRole = type(pol.trusted_mechanism_providers) == "table"
                          and pol.trusted_mechanism_providers[tostring(role)] or nil
    local requireExplicit = (opts.require_explicit_trust == true)
                            or (opts.isolation == "sandboxed_strict")
                            or (pol.require_explicit_mechanism_trust == true)
    if type(trustedByRole) ~= "table" or #trustedByRole == 0 then
        if requireExplicit then
            return false, "E_PERMISSION_DENIED: explicit trust anchor required for mechanism role '"
                          .. tostring(role) .. "' (no trusted_mechanism_providers configured)"
        end
    else
        local matched = false
        for _, entry in ipairs(trustedByRole) do
            if type(entry) == "string" then
                if entry == manifest.name or entry == manifest.key then
                    matched = true; break
                end
            elseif type(entry) == "table" then
                local idOk = (not entry.port or entry.port == manifest.name)
                             and (not entry.key or entry.key == manifest.key)
                local digestOk = true
                if entry.content_digest then
                    digestOk = (manifest.content_digest ~= nil and entry.content_digest == manifest.content_digest)
                end
                if entry.sha256 then
                    digestOk = digestOk and type(manifest.native_plugin) == "table"
                               and (entry.sha256 == manifest.native_plugin.sha256)
                end
                if idOk and digestOk then matched = true; break end
            end
        end
        if not matched then
            return false, "E_PERMISSION_DENIED: plugin '" .. tostring(manifest.name or manifest.key)
                          .. "' is not trusted for mechanism role '" .. tostring(role) .. "'"
        end
    end
    -- Recursively verify integrity of this mechanism provider's entire runtime closure.
    local visited = {}
    local function verify_node(k)
        if visited[k] then return true end
        visited[k] = true
        local m = (allManifests and allManifests[k]) or (k == manifest.key and manifest or nil)
        if not m then
            return false, "E_BROKEN_PLUGIN_DEPENDENCY: missing runtime dep '" .. tostring(k) .. "' of trusted mechanism"
        end
        if m.prefix and m.prefix ~= "" and not fs.isdir(m.prefix) then
            return false, "E_BROKEN_PLUGIN_DEPENDENCY: missing prefix for '" .. tostring(k) .. "'"
        end
        for kHint, ref in pairs(m.runtime_dep_refs or {}) do
            if type(ref) == "table" then
                local refKey = ref.output_key or (type(kHint) == "string" and kHint or nil)
                if refKey then
                    local dm = allManifests and allManifests[refKey]
                    if not dm then
                        return false, "E_BROKEN_PLUGIN_DEPENDENCY: missing referenced dep '" .. tostring(refKey) .. "'"
                    end
                    local expContent = ref.expected_content_digest or ref.content_digest
                    local expManifest = ref.expected_manifest_digest or ref.manifest_digest
                    if expContent and expContent ~= "" and dm.content_digest ~= expContent then
                        return false, "E_ARTIFACT_CONTENT_CONFLICT: trusted mechanism dep '" .. tostring(refKey) .. "' content_digest mismatch"
                    end
                    if expManifest and expManifest ~= "" and dm.manifest_digest ~= expManifest then
                        return false, "E_ARTIFACT_CONTENT_CONFLICT: trusted mechanism dep '" .. tostring(refKey) .. "' manifest_digest mismatch"
                    end
                end
            end
        end
        if type(m.native_plugin) == "table" and m.native_plugin.sha256 then
            local p = util.isabs(m.native_plugin.rel_path or "") and m.native_plugin.rel_path
                      or util.join(m.prefix or "", m.native_plugin.rel_path or "")
            if not fs.isfile(p) or fs.sha256_file(p) ~= m.native_plugin.sha256 then
                return false, "E_ARTIFACT_CONTENT_CONFLICT: native plugin binary digest mismatch for '" .. tostring(k) .. "'"
            end
        end
        for _, rk in ipairs(m.runtime_deps or {}) do
            local rkey = type(rk) == "table" and (rk.output_key or rk.key) or tostring(rk)
            local ok, err = verify_node(rkey)
            if not ok then return false, err end
        end
        return true
    end
    return verify_node(manifest.key)
end

-- Build a permission-checked `fs` proxy for a port/plugin execution context.
function M.make_fs_proxy(opts)
    opts = opts or {}
    local readRoots = opts.read_roots or {}
    local writeRoots = opts.write_roots or {}
    local unrestrictedRead = (opts.unrestricted_read == true)
    local allowExtSymlink = (opts.allow_external_symlink == true)
    local slotRoot = opts.slot_root
    local ownerId = tostring(opts.owner_id or "<unknown-port>")
    local canonRootCache = opts.canon_cache or {}
    local function getAllowedTargetRoots()
        local out = {}
        for _, r in ipairs(readRoots) do out[#out + 1] = r end
        for _, r in ipairs(writeRoots) do out[#out + 1] = r end
        return out
    end

    local function fail_forbidden(opName, p)
        local msg = "port '" .. ownerId .. "' attempted forbidden " .. opName
            .. " on permanently banned path '" .. tostring(p)
            .. "' (/tmp, /var/tmp, and /root/.cache are permanently banned)"
        if sys and type(sys.fatal_abort) == "function" then
            sys.fatal_abort("E_FORBIDDEN_HOST_DIR", msg)
        end
        error("E_FORBIDDEN_HOST_DIR: " .. msg)
    end

    local function fail_outside_or_sandbox(opName, p, normP, fallbackMsg)
        local isOutsideStore = paths.configured and (not paths.is_inside(normP, paths.store_root()))
        if isOutsideStore and sys and type(sys.fs_gate_is_enforced) == "function"
           and sys.fs_gate_is_enforced() and type(sys.fatal_abort) == "function" then
            sys.fatal_abort("E_OUTSIDE_STORE_ACCESS_FORBIDDEN",
                "port '" .. ownerId .. "' attempted undeclared " .. opName
                .. " outside --store: " .. tostring(p) .. " (canonical: " .. tostring(normP) .. ")")
        end
        error(fallbackMsg)
    end

    local function assertRead(p)
        if is_forbidden_lexical(p) then fail_forbidden("read", p) end
        local normP = paths.norm(p)
        if is_forbidden_lexical(normP) then fail_forbidden("read", p) end
        if unrestrictedRead then
            if is_inside_store_if_configured(normP)
               or M.is_conventional_system_dir(normP)
               or check_canon_in_list(normP, readRoots, canonRootCache)
               or check_canon_in_list(normP, writeRoots, canonRootCache) then
                return
            end
            fail_outside_or_sandbox("read", p, normP,
                "E_SANDBOX_VIOLATION: channel read outside conventional system/store roots: " .. tostring(p))
        end
        if check_canon_in_list(normP, readRoots, canonRootCache) or check_canon_in_list(normP, writeRoots, canonRootCache) then
            return
        end
        fail_outside_or_sandbox("read", p, normP, "E_SANDBOX_VIOLATION: read outside permitted roots: " .. tostring(p))
    end

    local function assertStatRead(p)
        if is_forbidden_lexical(p) then fail_forbidden("stat/probe", p) end
        local normP = paths.norm(p)
        if is_forbidden_lexical(normP) then fail_forbidden("stat/probe", p) end
        if unrestrictedRead then
            if is_inside_store_if_configured(normP)
               or M.is_conventional_system_dir(normP)
               or check_canon_in_list(normP, readRoots, canonRootCache)
               or check_canon_in_list(normP, writeRoots, canonRootCache) then
                return true
            end
            fail_outside_or_sandbox("stat/probe", p, normP,
                "E_SANDBOX_VIOLATION: channel stat/probe outside conventional system/store roots: " .. tostring(p))
        end
        if check_canon_in_list(normP, readRoots, canonRootCache) or check_canon_in_list(normP, writeRoots, canonRootCache) then
            return true
        end
        fail_outside_or_sandbox("stat/probe", p, normP, "E_SANDBOX_VIOLATION: stat/probe outside permitted roots: " .. tostring(p))
    end

    local function assertWrite(p, opName, skipGuard)
        if is_forbidden_lexical(p) then fail_forbidden(opName or "write", p) end
        local okW, normOrErr = pcall(paths.assert_write, p)
        if not okW then
            fail_outside_or_sandbox(opName or "write", p, paths.norm(p), tostring(normOrErr))
        end
        local normP = normOrErr
        if is_forbidden_lexical(normP) then fail_forbidden(opName or "write", p) end
        if #writeRoots > 0 and not check_canon_in_list(normP, writeRoots, canonRootCache) then
            fail_outside_or_sandbox(opName or "write", p, normP,
                "E_SANDBOX_VIOLATION: write outside permitted port roots: " .. tostring(p))
        end
        if not skipGuard then
            safety.guard_fs(opName or "write", p, nil, { write_roots = writeRoots })
        end
    end

    local function assertUnlink(p, skipGuard)
        if is_forbidden_lexical(p) then fail_forbidden("unlink", p) end
        local okU, errU = pcall(paths.assert_unlink_safe, p)
        if not okU then
            fail_outside_or_sandbox("unlink", p, paths.norm_parent(p), tostring(errU))
        end
        if #writeRoots > 0 then
            local np = paths.norm_parent(p)
            if is_forbidden_lexical(np) then fail_forbidden("unlink", p) end
            local ok = false
            for _, r in ipairs(writeRoots) do
                if type(r) == "string" and r ~= "" then
                    local canonR = canonRootCache[r]
                    if not canonR then
                        canonR = paths.norm(r)
                        canonRootCache[r] = canonR
                    end
                    if paths.within_canon(np, canonR) then
                        ok = true; break
                    end
                end
            end
            if not ok then
                fail_outside_or_sandbox("unlink", p, np,
                    "E_SANDBOX_VIOLATION: unlink outside permitted port roots: " .. tostring(p))
            end
        end
        if not skipGuard then
            safety.guard_fs("rm", p, nil, { write_roots = writeRoots })
        end
    end

    return {
        read = function(p) assertRead(p); safety.guard_fs("read", p, nil, { write_roots = writeRoots }); return fs.read(p) end,
        read_head = function(p, n) assertRead(p); safety.guard_fs("read", p, nil, { write_roots = writeRoots }); return fs.read_head(p, n) end,
        lines = function(p) assertRead(p); safety.guard_fs("read", p, nil, { write_roots = writeRoots }); return fs.lines(p) end,
        isfile = function(p) assertStatRead(p); return fs.isfile(p) end,
        isdir = function(p) assertStatRead(p); return fs.isdir(p) end,
        exists = function(p) assertStatRead(p); return fs.exists(p) end,
        is_symlink = function(p) assertStatRead(p); return fs.is_symlink(p) end,
        is_executable = function(p) assertStatRead(p); return fs.is_executable(p) end,
        readlink = function(p) assertStatRead(p); return fs.readlink(p) end,
        lstat = function(p) assertStatRead(p); return fs.lstat(p) end,
        listdir = function(p) assertRead(p); safety.guard_fs("listdir", p, nil, { write_roots = writeRoots }); return fs.listdir(p) end,
        walk_files = function(p) assertRead(p); safety.guard_fs("listdir", p, nil, { write_roots = writeRoots }); return fs.walk_files(p) end,
        walk_tree = function(p) assertRead(p); safety.guard_fs("listdir", p, nil, { write_roots = writeRoots }); return fs.walk_tree(p) end,
        mtime = function(p) assertStatRead(p); return fs.mtime(p) end,
        size = function(p) assertStatRead(p); return fs.size(p) end,
        realpath = function(p) assertStatRead(p); return fs.realpath(p) end,
        sha256_file = function(p) assertRead(p); safety.guard_fs("read", p, nil, { write_roots = writeRoots }); return fs.sha256_file(p) end,
        sha256_files = function(root, relPaths)
            assertRead(root)
            safety.guard_fs("read", root, nil, { write_roots = writeRoots })
            return fs.sha256_files(root, relPaths)
        end,
        cwd = function() return fs.cwd() end,
        mkdirs = function(p) assertWrite(p, "mkdirs"); return fs.mkdirs(p) end,
        write = function(p, data) assertWrite(p, "write"); return fs.write(p, data) end,
        append = function(p, data) assertWrite(p, "append"); return fs.append(p, data) end,
        copy = function(src, dst)
            assertRead(src); assertWrite(dst, "copy", true)
            safety.guard_fs("copy", src, dst, { write_roots = writeRoots })
            return fs.copy(src, dst)
        end,
        copy_files = function(srcRoot, dstRoot, relPaths)
            assertRead(srcRoot); assertWrite(dstRoot, "copy_tree", true)
            safety.guard_fs("copy_tree", srcRoot, dstRoot, { write_roots = writeRoots })
            return fs.copy_files(srcRoot, dstRoot, relPaths)
        end,
        copy_tree = function(src, dst)
            assertRead(src); assertWrite(dst, "copy_tree", true)
            safety.guard_fs("copy_tree", src, dst, { write_roots = writeRoots })
            return fs.copy_tree(src, dst, {
                slot_root = slotRoot,
                allowed_target_roots = getAllowedTargetRoots(),
                allow_external_target = allowExtSymlink,
            })
        end,
        rename = function(src, dst, ropts)
            assertWrite(src, "rename", true); assertWrite(dst, "rename", true)
            safety.guard_fs("rename", src, dst, { write_roots = writeRoots })
            return fs.rename(src, dst, ropts)
        end,
        move_tree_contents = function(src, dst)
            assertWrite(src, "move_tree_contents", true); assertWrite(dst, "move_tree_contents", true)
            safety.guard_fs("rename", src, dst, { write_roots = writeRoots })
            return fs.move_tree_contents(src, dst)
        end,
        chmod = function(p, mode) assertWrite(p, "chmod"); return fs.chmod(p, mode) end,
        rm = function(p) assertUnlink(p); return fs.rm(p) end,
        with_lock = function(lockPath, fn, lopts) assertWrite(lockPath, "write"); return fs.with_lock(lockPath, fn, lopts) end,
        symlink = function(target, link)
            -- SECURITY: NEVER accept caller-controlled `sopts.allow_external_target`!
            -- External symlink permission comes strictly from microkernel policy `allowExtSymlink`.
            assertUnlink(link, true)
            safety.guard_fs("symlink", target, link, { write_roots = writeRoots })
            return fs.symlink(target, link, {
                slot_root = slotRoot,
                allowed_target_roots = getAllowedTargetRoots(),
                allow_external_target = allowExtSymlink,
            })
        end,
    }
end

-- Create a non-serializable redacted secret accessor gated by `permissions.secrets`.
-- Strictly reads `GCPKG_SECRET_<name>` ONLY (never arbitrary host env vars!).
-- Returns a non-serializable handle with `:reveal()` (and redacted `tostring`).
function M.make_secret_fn(permissions)
    local allowed = {}
    if type(permissions) == "table" and type(permissions.secrets) == "table" then
        for _, name in ipairs(permissions.secrets) do
            allowed[tostring(name)] = true
        end
    end
    return function(name)
        name = tostring(name or "")
        if not allowed[name] then
            error("E_SANDBOX_VIOLATION: undeclared secret '" .. name .. "' (declare under permissions.secrets)")
        end
        local val = sys.getenv("GCPKG_SECRET_" .. name)
        if not val or val == "" then
            return nil
        end
        M.register_secret_redaction(val)
        -- Non-serializable redacted handle: contains NO raw string field, so `json.encode`
        -- or `tostring()` NEVER leaks the secret! Callers invoke `:reveal()` explicitly.
        return setmetatable({
            name = name,
            reveal = function() return val end,
        }, {
            __tostring = function() return "<secret:" .. name .. ">" end,
            __metatable = "gcpkg.secret",
        })
    end
end

local function clone_stdlib(tbl, skipKeys)
    local copy = {}
    for k, v in pairs(tbl) do
        if not (skipKeys and skipKeys[k]) then
            copy[k] = v
        end
    end
    return copy
end

-- Construct a fresh sealed `_ENV` table with ZERO direct access to `gcpkg.sys`.
function M.create_env(opts)
    opts = opts or {}
    local perms = type(opts.permissions) == "table" and opts.permissions or {}
    local scope = opts.scope
    local env = {
        assert = assert,
        error = error,
        ipairs = ipairs,
        pairs = pairs,
        next = next,
        select = select,
        tonumber = tonumber,
        tostring = tostring,
        type = type,
        pcall = pcall,
        xpcall = xpcall,
        setmetatable = setmetatable,
        getmetatable = getmetatable,
        rawget = rawget,
        rawset = rawset,
        rawequal = rawequal,
        rawlen = rawlen,
        -- Isolated shallow copies so no port/plugin can poison the microkernel's live stdlib tables!
        table = clone_stdlib(table),
        string = clone_stdlib(string, { dump = true }),
        math = clone_stdlib(math),
        utf8 = clone_stdlib(utf8),
        print = print,
        warn = warn,
        os = {
            time = os.time,
            date = os.date,
            clock = os.clock,
            difftime = os.difftime,
            getenv = function(k)
                local allowEnv = perms.env_read
                if allowEnv == true or (type(allowEnv) == "table" and util.contains(allowEnv, k)) then
                    return sys.getenv(k)
                end
                error("E_SANDBOX_VIOLATION: os.getenv('" .. tostring(k) .. "') denied (declare permissions.env_read)")
            end,
        },
    }

    if opts.port_dir then env.GCPKG_PORT_DIR = opts.port_dir end
    if opts.port_meta then env.GCPKG_PORT_META = util.deepcopy(opts.port_meta) end

    -- Scoped `require`: only pure stateless microkernel modules OR APIs explicitly
    -- exported by plugins inside `scope`. NEVER exposes `gcpkg.sys` or undeclared plugins!
    env.require = function(modName)
        modName = tostring(modName or "")
        if modName == "gcpkg.yaml" then
            return SAFE_YAML
        end
        if modName == "gcpkg.features" then
            return get_safe_features()
        end
        if SAFE_MODULES[modName] then
            return require(modName)
        end
        if scope and type(scope.resolve_module) == "function" then
            local mod = scope:resolve_module(modName)
            if mod ~= nil then return mod end
        end
        error("E_UNDECLARED_PLUGIN_DEPENDENCY: module '" .. modName
              .. "' is not available in this port's declared dependency scope")
    end

    -- Safe sibling loader for `<family>/_common.lua` or local helper scripts inside
    -- the port's own directory / family root directory (loaded under the SAME sealed `_ENV`).
    local canonCache = opts.canon_cache
    local function norm_cached(p)
        if canonCache then
            local c = canonCache[p]
            if c then return c end
            c = paths.norm(p)
            canonCache[p] = c
            return c
        end
        return paths.norm(p)
    end
    local siblingRoots = {}
    if opts.port_dir then
        siblingRoots[#siblingRoots + 1] = norm_cached(opts.port_dir)
        siblingRoots[#siblingRoots + 1] = norm_cached(util.dirname(opts.port_dir))
    end
    if opts.family_dir then
        siblingRoots[#siblingRoots + 1] = norm_cached(opts.family_dir)
    end
    if opts.extra_code_roots then
        for _, r in ipairs(opts.extra_code_roots) do
            siblingRoots[#siblingRoots + 1] = norm_cached(r)
        end
    end
    env.load_local = function(filePath)
        local target = util.isabs(filePath) and filePath or util.join(opts.port_dir or ".", filePath)
        if not check_path_list(target, siblingRoots, canonCache) then
            error("E_SANDBOX_VIOLATION: load_local refused path outside port/family directory: " .. tostring(target))
        end
        if type(opts.vfs) == "table" and type(opts.vfs.read) == "function" then
            local vCode = opts.vfs.read(target)
            if not vCode then
                error("E_FORMAL_MISSING_PLUGIN_FILE: load_local('" .. tostring(filePath) .. "') not installed in VirtualFS at " .. tostring(target))
            end
            local realSib = (not util.isabs(filePath) and type(opts.real_port_dir) == "string" and opts.real_port_dir ~= "")
                and util.join(opts.real_port_dir, filePath) or nil
            return M.load_chunk(vCode, target, { _env = env, real_path = realSib })
        end
        return sys.loadchunk_env(target, env)
    end

    -- Minimal safe `gcpkg` facade (NO `gcpkg.sys`!).
    env.gcpkg = {
        version = gcpkg.version,
        util = util,
        json = require("gcpkg.json"),
        yaml = SAFE_YAML,
        version_util = require("gcpkg.version"),
        log = require("gcpkg.log"),
        load_local = env.load_local,
    }
    env._G = env
    return env
end

-- Load and execute a Lua file inside a fresh or caller-provided sealed `_ENV`.
function M.load_file(path, opts)
    local env = (opts and opts._env) or M.create_env(opts)
    local ok, res = pcall(sys.loadchunk_env, path, env)
    if not ok then error(res, 0) end
    return res, env
end

-- Load and execute text-only Lua source code from memory (e.g., VirtualFS during --formal-test)
-- inside a fresh or caller-provided sealed `_ENV` (strictly rejects binary bytecode via "t").
-- In the C++20 sealed VM where global `load` is stripped (Red Line 2), falls back to
-- `sys.loadchunk_env(opts.real_path, env)` after proving VirtualFS bytes match `real_path`.
function M.load_chunk(code, chunkName, opts)
    opts = opts or {}
    local env = opts._env or M.create_env(opts)
    local src = tostring(code or "")
    if type(load) == "function" then
        local fn, loadErr = load(src, "@" .. tostring(chunkName or "virtual"), "t", env)
        if not fn then error(loadErr, 0) end
        local ok, res = pcall(fn)
        if not ok then error(res, 0) end
        return res, env
    end
    if type(opts.real_path) == "string" and opts.real_path ~= "" and fs.isfile(opts.real_path) then
        local disk = fs.read(opts.real_path)
        if disk ~= src then
            error("E_FORMAL_PLUGIN_INIT_FAILED: VirtualFS bytes differ from source file " .. opts.real_path, 0)
        end
        local ok, res = pcall(sys.loadchunk_env, opts.real_path, env)
        if not ok then error(res, 0) end
        return res, env
    end
    error("E_FORMAL_PLUGIN_INIT_FAILED: global load stripped and no real_path provided for " .. tostring(chunkName), 0)
end

return M
