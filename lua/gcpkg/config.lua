-- gcpkg.config -- 100% domain-agnostic configuration & store-root resolver.
--
-- Microkernel contract:
--   ZERO hardcoded compiler/toolchain/linker/OS/ABI key names.
--   Stores generic key/section maps (`store`, `ports`, `providers`, `profiles`,
--   plus opaque plugin sections) inside `<store>/.gcpkg/config.yaml` (or
--   `<program_root>/.gcpkg/config.yaml` for bootstrap `store:` lookup).
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local yaml = require("gcpkg.yaml")
local json = require("gcpkg.json")
local paths = require("gcpkg.paths")
local sys = gcpkg.sys
local M = {}

local function getenv(key)
    return sys.getenv(key) or ""
end

local function home_dir()
    local h = getenv("HOME")
    if h ~= "" then return h end
    local up = getenv("USERPROFILE")
    if up ~= "" then return up end
    return fs.cwd()
end

function M.home()
    local explicit = getenv("GCPKG_HOME")
    if explicit ~= "" then return util.abs(explicit) end
    return util.join(home_dir(), ".gcpkg")
end

local function expand(path)
    path = tostring(path or "")
    if path == "~" then
        path = home_dir()
    elseif path:sub(1, 2) == "~/" or path:sub(1, 2) == "~\\" then
        path = util.join(home_dir(), path:sub(3))
    end
    return util.abs(path)
end

function M.bootstrap_path()
    local explicit = getenv("GCPKG_CONFIG")
    if explicit ~= "" then return util.abs(explicit) end
    local pr = paths.program_root()
    if pr then return util.join(pr, ".gcpkg", "config.yaml") end
    return nil
end

function M.path()
    local explicit = getenv("GCPKG_CONFIG")
    if explicit ~= "" then return util.abs(explicit) end
    local ok, state = pcall(paths.state_root)
    if ok and state then return util.join(state, "config.yaml") end
    return M.bootstrap_path()
end

function M.read()
    local p = M.path()
    if p and fs.isfile(p) then
        return yaml.parse_file(p) or {}, p
    end
    local bp = M.bootstrap_path()
    if bp and bp ~= p and fs.isfile(bp) then
        return yaml.parse_file(bp) or {}, bp
    end
    return {}, nil
end

local function write_doc(target, doc)
    paths.with_temp_root(util.dirname(target), function()
        -- JSON is valid YAML 1.2 and round-trips deterministically with zero quoting bugs;
        -- atomic_write guarantees power-loss durability.
        fs.atomic_write(target, json.encode(doc, true) .. "\n")
    end)
end

function M.get(section, key, st)
    local doc = st and M.read_for_store(st) or M.read()
    if key == nil then
        return doc[section]
    end
    local blk = doc[section]
    return type(blk) == "table" and blk[key] or nil
end

function M.set(section, key, value, st)
    local target = (type(st) == "table" and st.state) and util.join(st.state, "config.yaml")
                   or assert(M.path(), "gcpkg.config: store boundary not configured")
    local doc = fs.isfile(target) and (yaml.parse_file(target) or {}) or {}
    if key == nil then
        doc[section] = value
    else
        if type(doc[section]) ~= "table" then doc[section] = {} end
        doc[section][key] = value
    end
    write_doc(target, doc)
    return value
end

function M.store()
    local bp = M.bootstrap_path()
    if bp and fs.isfile(bp) then
        local doc = yaml.parse_file(bp) or {}
        if type(doc.store) == "string" and doc.store ~= "" then
            return doc.store, bp
        end
    end
    local doc, src = M.read()
    if type(doc.store) == "string" and doc.store ~= "" then
        return doc.store, src
    end
    return nil, nil
end

function M.set_store(path)
    if not path or path == "" then error("store set needs a directory") end
    local target = assert(M.bootstrap_path() or M.path(), "gcpkg.config: store boundary not configured")
    local doc = fs.isfile(target) and (yaml.parse_file(target) or {}) or {}
    local absolute = expand(path)
    doc.store = absolute
    write_doc(target, doc)
    return absolute
end

function M.unset_store()
    local target = assert(M.bootstrap_path() or M.path(), "gcpkg.config: store boundary not configured")
    local doc = fs.isfile(target) and (yaml.parse_file(target) or {}) or {}
    doc.store = nil
    write_doc(target, doc)
end

function M.read_for_store(st)
    if type(st) == "table" and st.state then
        local p = util.join(st.state, "config.yaml")
        if fs.isfile(p) then
            return yaml.parse_file(p) or {}, p
        end
        return {}, p
    end
    return M.read()
end

-- Generic `@capability` provider map (`{ ["@http"] = "plugins/acquire/curl-http", ... }`).
-- Accepts optional `st` so multi-store workflows (`--control-store` + `--store`) NEVER
-- cross-contaminate via global `paths.state_root()`.
function M.read_providers(st)
    local doc = st and M.read_for_store(st) or M.read()
    local out = {}
    if type(doc.providers) == "table" then
        for k, v in pairs(doc.providers) do
            if v ~= nil then out[tostring(k)] = tostring(v) end
        end
    end
    return out
end

function M.set_provider(capOrPort, providerPort, st)
    local target = (type(st) == "table" and st.state) and util.join(st.state, "config.yaml")
                   or assert(M.path(), "gcpkg.config: store boundary not configured")
    local doc = fs.isfile(target) and (yaml.parse_file(target) or {}) or {}
    if type(doc.providers) ~= "table" then doc.providers = {} end
    if providerPort == nil or providerPort == "" then
        doc.providers[tostring(capOrPort)] = nil
    else
        doc.providers[tostring(capOrPort)] = tostring(providerPort)
    end
    write_doc(target, doc)
    return doc.providers[tostring(capOrPort)]
end

-- Store-scoped per-port (or `"*"` global) default installation mode policy
-- (`modes:` in `<store>/.gcpkg/config.yaml`, e.g. `{ ["ports/7zip--ip7zip"] = "source" }`).
function M.read_modes(st)
    local doc = st and M.read_for_store(st) or M.read()
    local out = {}
    if type(doc.modes) == "table" then
        for k, v in pairs(doc.modes) do
            if v ~= nil and tostring(v) ~= "" then out[tostring(k)] = tostring(v) end
        end
    end
    if type(doc.default_mode) == "string" and doc.default_mode ~= "" and not out["*"] then
        out["*"] = doc.default_mode
    end
    return out
end

function M.set_mode(portOrStar, modeName, st)
    local target = (type(st) == "table" and st.state) and util.join(st.state, "config.yaml")
                   or assert(M.path(), "gcpkg.config: store boundary not configured")
    local doc = fs.isfile(target) and (yaml.parse_file(target) or {}) or {}
    if type(doc.modes) ~= "table" then doc.modes = {} end
    if modeName == nil or modeName == "" then
        doc.modes[tostring(portOrStar)] = nil
    else
        doc.modes[tostring(portOrStar)] = tostring(modeName)
    end
    write_doc(target, doc)
    return doc.modes[tostring(portOrStar)]
end

-- Store-scoped exact installed artifact pins (`pins:` in `<store>/.gcpkg/config.yaml`,
-- e.g. `{ ["ports/7zip--ip7zip"] = "ports__7zip--ip7zip-26.06.1-a1b2c3d4e5f6" }`).
function M.read_pins(st)
    local doc = st and M.read_for_store(st) or M.read()
    local out = {}
    if type(doc.pins) == "table" then
        for k, v in pairs(doc.pins) do
            if v ~= nil and tostring(v) ~= "" then out[tostring(k)] = tostring(v) end
        end
    end
    return out
end

function M.set_pin(portId, manifestKey, st)
    local target = (type(st) == "table" and st.state) and util.join(st.state, "config.yaml")
                   or assert(M.path(), "gcpkg.config: store boundary not configured")
    local doc = fs.isfile(target) and (yaml.parse_file(target) or {}) or {}
    if type(doc.pins) ~= "table" then doc.pins = {} end
    if manifestKey == nil or manifestKey == "" then
        doc.pins[tostring(portId)] = nil
    else
        doc.pins[tostring(portId)] = tostring(manifestKey)
    end
    write_doc(target, doc)
    return doc.pins[tostring(portId)]
end

function M.prune_dangling_pins(st, validManifests, dryRun)
    local target = (type(st) == "table" and st.state) and util.join(st.state, "config.yaml") or nil
    if not target or not fs.isfile(target) then return {} end
    local doc = yaml.parse_file(target) or {}
    if type(doc.pins) ~= "table" then return {} end
    local pruned = {}
    for portId, key in pairs(doc.pins) do
        if not validManifests[key] then
            pruned[#pruned + 1] = tostring(portId) .. "=" .. tostring(key)
            if not dryRun then doc.pins[portId] = nil end
        end
    end
    table.sort(pruned)
    if #pruned > 0 and not dryRun then
        write_doc(target, doc)
    end
    return pruned
end

-- Store-scoped per-port detail options (`options:` in `<store>/.gcpkg/config.yaml`,
-- e.g. `{ ["ports/7zip--ip7zip"] = { ext_bin = "/opt/7z-26/7zz" } }`).
function M.read_options(st)
    local doc = st and M.read_for_store(st) or M.read()
    if type(doc.options) ~= "table" then return {} end
    return util.deepcopy(doc.options)
end

-- Named profile coordinate aliases (stored in user/store config, NEVER as YAML-only ports).
function M.read_profile_alias(name, st)
    local doc = st and M.read_for_store(st) or M.read()
    if type(doc.profiles) == "table" and type(doc.profiles[name]) == "table" then
        return util.deepcopy(doc.profiles[name])
    end
    return nil
end

-- Generic remote port registries list (`registries:` in `<store>/.gcpkg/config.yaml`, Boundary #80).
-- Microkernel treats entries as opaque URI strings or `{ name, url/uri, scope_prefixes, ... }` tables.
function M.read_registries(st)
    local doc = st and M.read_for_store(st) or M.read()
    if type(doc.registries) ~= "table" then return {} end
    return util.deepcopy(doc.registries)
end

function M.set_registries(list, st)
    local target = (type(st) == "table" and st.state) and util.join(st.state, "config.yaml")
                   or assert(M.path(), "gcpkg.config: store boundary not configured")
    local doc = fs.isfile(target) and (yaml.parse_file(target) or {}) or {}
    doc.registries = util.as_array(util.deepcopy(list or {}))
    write_doc(target, doc)
    return doc.registries
end

function M.add_registry(entry, st)
    if type(entry) == "string" then
        entry = { uri = entry }
    end
    assert(type(entry) == "table" and (entry.uri or entry.url), "gcpkg.config.add_registry: uri required")
    local uri = tostring(entry.uri or entry.url)
    local name = entry.name and tostring(entry.name) or nil
    local list = M.read_registries(st)
    local replaced = false
    for i, r in ipairs(list) do
        local rUri = type(r) == "table" and tostring(r.uri or r.url or "") or tostring(r)
        local rName = type(r) == "table" and r.name and tostring(r.name) or nil
        if (name and rName == name) or rUri == uri then
            list[i] = util.deepcopy(entry)
            replaced = true
            break
        end
    end
    if not replaced then
        list[#list + 1] = util.deepcopy(entry)
    end
    return M.set_registries(list, st)
end

function M.remove_registry(nameOrUri, st)
    local needle = tostring(nameOrUri or "")
    assert(needle ~= "", "gcpkg.config.remove_registry: name or uri required")
    local list = M.read_registries(st)
    local kept = {}
    local removed = 0
    for _, r in ipairs(list) do
        local rUri = type(r) == "table" and tostring(r.uri or r.url or "") or tostring(r)
        local rName = type(r) == "table" and r.name and tostring(r.name) or nil
        if rName == needle or rUri == needle then
            removed = removed + 1
        else
            kept[#kept + 1] = r
        end
    end
    M.set_registries(kept, st)
    return removed, kept
end

-- Store-scoped security policy (`policy:` in `<store>/.gcpkg/config.yaml`, §8.11 Contract 9):
--   { min_isolation, exec, net, host_mutate, fs_read, fs_write, host_caps, limits,
--     trusted_mechanism_providers = { [role] = { ... } } }
function M.read_policy(st)
    local doc = st and M.read_for_store(st) or M.read()
    if type(doc.policy) ~= "table" then return {} end
    return util.deepcopy(doc.policy)
end

-- Store-scoped explicitly accepted BootstrapRoots (`bootstrap_roots:` in config.yaml, §8.11 Contract 3).
function M.read_bootstrap_roots(st)
    local doc = st and M.read_for_store(st) or M.read()
    if type(doc.bootstrap_roots) ~= "table" then return {} end
    return util.deepcopy(doc.bootstrap_roots)
end

function M.resolve(explicit)
    if explicit and explicit ~= "" then return expand(explicit), "--store" end
    local envStore = getenv("GCPKG_STORE")
    if envStore ~= "" then return expand(envStore), "GCPKG_STORE" end
    local configured, cfgSrc = M.store()
    if configured then return expand(configured), cfgSrc or M.path() or "config.yaml" end
    local pr = paths.program_root()
    if pr then return util.join(pr, "store"), "default" end
    error("gcpkg: cannot locate default store; pass --store=DIR")
end

return M
