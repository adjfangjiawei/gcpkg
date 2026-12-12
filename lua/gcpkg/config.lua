-- User-level configuration that must be readable before a package store exists.
--
-- The store directory itself is selected here, so this file lives outside the
-- store: $XDG_CONFIG_HOME/gcpkg/config.yaml (or ~/.config/gcpkg/config.yaml).
-- GCPKG_CONFIG may point at a different file; GCPKG_STORE / GCPKG_HOME and
-- --store still take precedence for a single invocation.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local yaml = require("gcpkg.yaml")
local json = require("gcpkg.json")
local paths = require("gcpkg.paths")
local M = {}

local CORE_TOOLCHAIN_KEYS = {
    "cc", "cxx", "ld", "linker", "target", "triple", "sysroot",
    "cross_prefix", "driver",
    "libc", "libc_version", "cxx_stdlib", "cxx11_abi",
    "isa", "abi_backend",
}
local CORE_PATH_KEYS = { sysroot = true }

local function all_toolchain_keys()
    local list, seen = {}, {}
    local pathKeys = util.deepcopy(CORE_PATH_KEYS)
    for _, k in ipairs(CORE_TOOLCHAIN_KEYS) do
        seen[k] = true
        list[#list + 1] = k
    end
    local okTc, tc = pcall(require, "gcpkg.toolchain")
    if okTc and tc and type(tc.config_keys) == "function" then
        local drvKeys, drvPathKeys = tc.config_keys()
        for _, k in ipairs(util.keys(drvKeys or {})) do
            if not seen[k] then seen[k] = true; list[#list + 1] = k end
        end
        for k, v in pairs(drvPathKeys or {}) do
            if v then pathKeys[k] = true end
        end
    end
    return list, pathKeys
end

local function contains(list, value)
    for _, v in ipairs(list) do if v == value then return true end end
    return false
end

local function getenv(key)
    return gcpkg.sys.getenv(key) or ""
end

local function home_dir()
    local h = getenv("HOME")
    if h ~= "" then return h end
    return fs.cwd()
end

function M.home()
    return util.join(home_dir(), ".gcpkg")
end

local function config_home()
    local xdg = getenv("XDG_CONFIG_HOME")
    if xdg ~= "" then return util.join(xdg, "gcpkg") end
    return util.join(home_dir(), ".config", "gcpkg")
end

-- Persistent config lives INSIDE the store (or `<program_root>/.gcpkg/config.yaml`
-- for bootstrap settings like `store:` that must be readable before a store is
-- configured). A legacy `~/.config/gcpkg/config.yaml` is still READ for fallback
-- but never written.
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

local function read_with_source()
    local p = M.path()
    if p and fs.isfile(p) then return yaml.parse_file(p) or {}, p end
    local bp = M.bootstrap_path()
    if bp and bp ~= p and fs.isfile(bp) then return yaml.parse_file(bp) or {}, bp end
    local legacy = util.join(config_home(), "config.yaml")
    if fs.isfile(legacy) then return yaml.parse_file(legacy) or {}, legacy end
    return {}, nil
end

function M.read()
    local doc = read_with_source()
    return doc
end

-- compiler:/toolchain: blocks are the canonical user/project toolchain config;
-- flat keys are accepted for compatibility. Nested blocks win over flat keys.
function M.toolchain_block(y)
    y = type(y) == "table" and y or {}
    local keys = all_toolchain_keys()
    local out = {}
    for _, key in ipairs(keys) do
        if type(y[key]) == "string" and y[key] ~= "" then out[key] = y[key] end
    end
    for _, block in ipairs({ y.compiler, y.toolchain }) do
        if type(block) == "table" then
            for k, v in pairs(block) do
                if type(v) == "string" and v ~= "" then
                    out[tostring(k)] = v
                end
            end
        end
    end
    return out
end

function M.read_toolchain()
    return M.toolchain_block(M.read() or {})
end

function M.store()
    local bp = M.bootstrap_path()
    if bp and fs.isfile(bp) then
        local doc = yaml.parse_file(bp) or {}
        if type(doc.store) == "string" and doc.store ~= "" then
            return doc.store, bp
        end
    end
    local doc, src = read_with_source()
    local value = doc.store
    if type(value) == "string" and value ~= "" then
        return value, src
    end
    return nil, nil
end

local function expand(path)
    path = tostring(path or "")
    if path == "~" then
        path = home_dir()
    elseif path:sub(1, 2) == "~/" then
        path = util.join(home_dir(), path:sub(3))
    end
    return util.abs(path)
end

local function without_store(lines)
    local out = {}
    for _, line in ipairs(lines or {}) do
        -- Anchor at column 0 so nested `store:` entries are never stripped.
        if not line:match("^store%s*:") then
            out[#out + 1] = line
        end
    end
    return out
end

function M.set_store(path)
    if path == nil or path == "" then
        error("store set needs a directory")
    end
    local target = M.bootstrap_path() or M.path()
    assert(target, "gcpkg: store boundary not configured")
    local absolute = expand(path)
    local lines = without_store(fs.lines(target))
    lines[#lines + 1] = "store: " .. json.encode(absolute)
    fs.write(target, table.concat(lines, "\n") .. "\n")
    return absolute
end

function M.unset_store()
    local target = M.bootstrap_path() or M.path()
    assert(target, "gcpkg: store boundary not configured")
    local lines = without_store(fs.lines(target))
    fs.write(target, table.concat(lines, "\n") .. "\n")
end

local function without_toolchain_block(lines, keys)
    local out, skipping = {}, false
    for _, line in ipairs(lines or {}) do
        if skipping then
            if line:match("^%s*$") or line:match("^%s+") then
                -- drop the old block's indented keys / blank lines
            else
                skipping = false
            end
        end
        if not skipping then
            if line:match("^compiler%s*:") or line:match("^toolchain%s*:") then
                skipping = true
            else
                local top = line:match("^([%w_]+)%s*:")
                if not (top and util.contains(keys, top)) then
                    out[#out + 1] = line
                end
            end
        end
    end
    return out
end

-- Persist one toolchain/ABI key without destroying `store:` or `triplets:` blocks.
function M.set_toolchain_value(key, value)
    local keys, pathKeys = all_toolchain_keys()
    assert(type(key) == "string" and key:match("^[%w_%-]+$"), "invalid toolchain key: " .. tostring(key))
    assert(M.path(), "gcpkg: store boundary not configured")
    local t = M.read_toolchain()
    if value == nil then
        t[key] = nil
    else
        local s = tostring(value)
        if pathKeys[key] or ((key == "cc" or key == "cxx" or key == "ld" or key == "linker") and
           (s:sub(1, 1) == "/" or s:sub(1, 2) == "~/" or s:sub(1, 2) == "./" or s:sub(1, 3) == "../")) then
            s = expand(s)
        end
        local okTc, tc = pcall(require, "gcpkg.toolchain")
        if okTc and tc and type(tc.validate_config) == "function" then
            tc.validate_config(key, s)
        end
        t[key] = s
    end
    local lines = without_toolchain_block(fs.lines(M.path()), keys)
    local body, emitted = {}, {}
    for _, k in ipairs(keys) do
        if t[k] then
            emitted[k] = true
            body[#body + 1] = "  " .. k .. ": " .. json.encode(tostring(t[k]))
        end
    end
    for _, k in ipairs(util.keys(t)) do
        if not emitted[k] and t[k] then
            body[#body + 1] = "  " .. k .. ": " .. json.encode(tostring(t[k]))
        end
    end
    local text = table.concat(lines, "\n")
    if text ~= "" then text = text .. "\n" end
    if #body > 0 then
        text = text .. "compiler:\n" .. table.concat(body, "\n") .. "\n"
    end
    fs.write(M.path(), text)
    return t[key]
end

function M.unset_toolchain_value(key)
    return M.set_toolchain_value(key, nil)
end

local function providers_path()
    local ok, state = pcall(paths.state_root)
    if ok and state then return util.join(state, "providers.json") end
    local pr = paths.program_root()
    if pr then return util.join(pr, ".gcpkg", "providers.json") end
    return nil
end

function M.read_providers()
    local out = {}
    local y = M.read() or {}
    local optionsMod = require("gcpkg.options")
    if type(y.providers) == "table" then
        for k, v in pairs(y.providers) do
            if v ~= nil then out[tostring(k)] = optionsMod.parse_provider(tostring(k), v) end
        end
    end
    local p = providers_path()
    if p and fs.isfile(p) then
        local ok, data = pcall(json.decode, fs.read(p) or "{}")
        if ok and type(data) == "table" then
            for k, v in pairs(data) do
                if v ~= nil then out[tostring(k)] = optionsMod.parse_provider(tostring(k), v) end
            end
        end
    end
    return out
end

function M.set_provider(portName, specStr)
    local p = assert(providers_path(), "gcpkg: store boundary not configured")
    local raw = {}
    if fs.isfile(p) then
        local ok, data = pcall(json.decode, fs.read(p) or "{}")
        if ok and type(data) == "table" then raw = data end
    end
    if specStr == nil or specStr == "" then
        raw[tostring(portName)] = nil
    else
        raw[tostring(portName)] = tostring(specStr)
    end
    fs.mkdirs(util.dirname(p))
    fs.write(p, json.encode(raw) .. "\n")
    return raw[tostring(portName)]
end

-- Precedence, highest first: --store, GCPKG_STORE, GCPKG_HOME, persistent
-- user config, then ~/.gcpkg.  A source label is returned for `gcpkg doctor`
-- and `gcpkg store show`.
function M.resolve(explicit)
    if explicit and explicit ~= "" then
        return util.abs(explicit), "--store"
    end
    local envStore = getenv("GCPKG_STORE")
    if envStore ~= "" then
        return util.abs(envStore), "GCPKG_STORE"
    end
    local legacyHome = getenv("GCPKG_HOME")
    if legacyHome ~= "" then
        return util.abs(legacyHome), "GCPKG_HOME"
    end
    local configured, cfgSrc = M.store()
    if configured then
        return util.abs(configured), cfgSrc or M.path() or "config.yaml"
    end
    -- R20: the implicit default store must NOT live in $HOME.  Keep it inside
    -- the gcpkg program directory, one of the two writable roots.
    local pr = paths.program_root()
    if pr then
        return util.join(pr, "store"), "default"
    end
    error("gcpkg: cannot locate the program directory for a default store; "
          .. "pass --store=DIR")
end

return M
