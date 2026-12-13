-- gcpkg.config -- Pure microkernel configuration & store-root resolver.
--
-- Microkernel contract:
--   Contains ZERO hardcoded compiler/linker/libc/stdlib/ISA/ABI key names.
--   Persistent store configuration lives inside `<store>/.gcpkg/config.yaml`
--   (or `<program_root>/.gcpkg/config.yaml` for bootstrap `store:` resolution).
--   Domain plugins dynamically declare their config keys & validators via
--   `bus.register_hook("config_keys", ...)` and `bus.register_hook("config_validate", ...)`.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local yaml = require("gcpkg.yaml")
local json = require("gcpkg.json")
local paths = require("gcpkg.paths")
local bus = require("gcpkg.bus")
local M = {}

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

local function legacy_config_home()
    local xdg = getenv("XDG_CONFIG_HOME")
    if xdg ~= "" then return util.join(xdg, "gcpkg") end
    return util.join(home_dir(), ".config", "gcpkg")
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
    local legacy = util.join(legacy_config_home(), "config.yaml")
    if fs.isfile(legacy) then return yaml.parse_file(legacy) or {}, legacy end
    return {}, nil
end

function M.read()
    local doc = read_with_source()
    return doc
end

-- Collect plugin-declared config keys dynamically (ZERO domain keys in kernel).
local function registered_keys()
    local list, seen, pathKeys = {}, {}, {}
    for _, item in ipairs(bus.collect("config_keys") or {}) do
        if type(item) == "table" then
            for _, k in ipairs(item.keys or {}) do
                local ks = tostring(k)
                if not seen[ks] then seen[ks] = true; list[#list + 1] = ks end
            end
            for k, v in pairs(item.path_keys or {}) do
                if v then pathKeys[tostring(k)] = true end
            end
        end
    end
    return list, pathKeys
end

function M.section_block(y, sectionNames)
    y = type(y) == "table" and y or {}
    local keys = registered_keys()
    local out = {}
    for _, key in ipairs(keys) do
        if type(y[key]) == "string" and y[key] ~= "" then out[key] = y[key] end
    end
    for _, sname in ipairs(sectionNames or { "compiler", "toolchain" }) do
        local block = y[sname]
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

function M.toolchain_block(y)
    return M.section_block(y, { "compiler", "toolchain" })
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

local function without_store(lines)
    local out = {}
    for _, line in ipairs(lines or {}) do
        if not line:match("^store%s*:") then out[#out + 1] = line end
    end
    return out
end

function M.set_store(path)
    if path == nil or path == "" then error("store set needs a directory") end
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

local function without_section_block(lines, keys)
    local out, skipping = {}, false
    for _, line in ipairs(lines or {}) do
        if skipping then
            if not (line:match("^%s*$") or line:match("^%s+")) then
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

function M.set_toolchain_value(key, value)
    local keys, pathKeys = registered_keys()
    assert(type(key) == "string" and key:match("^[%w_%-]+$"), "invalid config key: " .. tostring(key))
    assert(M.path(), "gcpkg: store boundary not configured")
    local t = M.read_toolchain()
    if value == nil then
        t[key] = nil
    else
        local s = tostring(value)
        if pathKeys[key] and (s:sub(1, 1) == "/" or s:sub(1, 2) == "~/" or s:sub(1, 2) == "./" or s:sub(1, 3) == "../") then
            s = expand(s)
        end
        bus.emit("config_validate", key, s)
        t[key] = s
    end
    local lines = without_section_block(fs.lines(M.path()), keys)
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
    local okOpt, optionsMod = pcall(require, "gcpkg.options")
    local function parse(k, v)
        if okOpt and optionsMod and type(optionsMod.parse_provider) == "function" then
            return optionsMod.parse_provider(k, v)
        end
        return type(v) == "table" and v or { name = tostring(v) }
    end
    if type(y.providers) == "table" then
        for k, v in pairs(y.providers) do
            if v ~= nil then out[tostring(k)] = parse(tostring(k), v) end
        end
    end
    local p = providers_path()
    if p and fs.isfile(p) then
        local ok, data = pcall(json.decode, fs.read(p) or "{}")
        if ok and type(data) == "table" then
            for k, v in pairs(data) do
                if v ~= nil then out[tostring(k)] = parse(tostring(k), v) end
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

function M.resolve(explicit)
    if explicit and explicit ~= "" then return util.abs(explicit), "--store" end
    local envStore = getenv("GCPKG_STORE")
    if envStore ~= "" then return util.abs(envStore), "GCPKG_STORE" end
    local legacyHome = getenv("GCPKG_HOME")
    if legacyHome ~= "" then return util.abs(legacyHome), "GCPKG_HOME" end
    local configured, cfgSrc = M.store()
    if configured then return util.abs(configured), cfgSrc or M.path() or "config.yaml" end
    local pr = paths.program_root()
    if pr then return util.join(pr, "store"), "default" end
    error("gcpkg: cannot locate the program directory for a default store; pass --store=DIR")
end

return M
