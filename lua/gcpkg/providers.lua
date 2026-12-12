-- gcpkg.providers -- Pure microkernel pluggable capability provider registry.
--
-- EVERY concrete mechanism in gcpkg is an interchangeable plugin provider:
--   * hasher          (e.g. builtin-sha256, host sha256sum, custom .so)
--   * downloader      (e.g. store curl, builtin-http, host curl, wget, custom .so)
--   * extractor       (e.g. store tar, builtin-archive, host tar, unzip, 7z, custom .so)
--   * vcs             (e.g. git, jj, hg, libgit2 .so)
--   * patcher         (e.g. patch, git-apply, custom)
--   * relocator       (e.g. patchelf, install_name_tool, custom .so)
--   * remote_transfer (e.g. ssh, rsync, s3, custom)
--   * proxy_adapter   (format_env / probe_proxy hooks contributed by plugins)
--
-- Providers are declared declaratively in `core-ports/providers.yaml`, loaded
-- lazily from their owning port directory, or registered dynamically at runtime
-- (including compiled native `.so`/`.dylib`/`.dll` Lua plugins via `gcpkg.plugins`).
-- Users can override the preferred provider for any capability via `config.yaml`
-- (`providers: { extractor: tar, downloader: curl, vcs: git }`) or `GCPKG_PROVIDER_<CAP>`.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local M = {
    _regCache = {},
    _loaded = {},
    _dynamic = {},
}

local function resolve_roots(roots)
    local ok, portMod = pcall(require, "gcpkg.port")
    local list = nil
    if type(roots) == "table" and #roots > 0 then
        list = roots
    elseif ok and portMod then
        local r = portMod.get_roots and portMod.get_roots() or nil
        if type(r) == "table" and #r > 0 then list = r
        elseif portMod.default_roots then list = portMod.default_roots() end
    end
    if ok and portMod and portMod.expand_roots then
        return portMod.expand_roots(list or {})
    end
    return list or {}
end

function M.reset()
    M._regCache = {}
    M._loaded = {}
end

--- Programmatically register a provider for a capability (Lua table or native `.so` module).
function M.register(capability, name, provider)
    assert(type(capability) == "string" and capability ~= "", "providers.register: capability required")
    assert(type(name) == "string" and name ~= "", "providers.register: name required")
    assert(type(provider) == "table", "providers.register: provider must be a table")
    provider.name = provider.name or name
    M._dynamic[capability] = M._dynamic[capability] or {}
    M._dynamic[capability][name] = provider
    return provider
end

local function load_registry(roots)
    local searchRoots = resolve_roots(roots)
    local cacheKey = table.concat(searchRoots, "|")
    if M._regCache[cacheKey] then return M._regCache[cacheKey] end

    local caps = {}
    for _, root in ipairs(searchRoots) do
        local p = util.join(root, "providers.yaml")
        if fs.isfile(p) then
            local ok, doc = pcall(yaml.parse_file, p)
            if ok and type(doc) == "table" and type(doc.providers) == "table" then
                for cap, entries in pairs(doc.providers) do
                    if type(entries) == "table" then
                        caps[cap] = caps[cap] or {}
                        for _, e in ipairs(entries) do
                            if type(e) == "table" and e.name and e.script then
                                local full = util.join(root, e.script)
                                if fs.isfile(full) then
                                    caps[cap][#caps[cap] + 1] = {
                                        name = tostring(e.name),
                                        script = full,
                                        dir = util.dirname(full),
                                        priority = tonumber(e.priority) or 50,
                                        port = e.port,
                                        native_plugin = e.native_plugin,
                                    }
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    M._regCache[cacheKey] = caps
    return caps
end

local function load_entry(entry)
    if M._loaded[entry.script] then return M._loaded[entry.script] end
    local prevDir = _G.GCPKG_PORT_DIR
    _G.GCPKG_PORT_DIR = entry.dir
    local ok, mod = pcall(gcpkg.sys.loadchunk, entry.script)
    _G.GCPKG_PORT_DIR = prevDir
    if not ok then error("provider '" .. entry.name .. "' failed to load (" .. entry.script .. "): " .. tostring(mod), 0) end
    if type(mod) == "table" then
        mod.name = mod.name or entry.name
        mod.priority = mod.priority or entry.priority
        mod._port = entry.port
        M._loaded[entry.script] = mod
        return mod
    end
    return nil
end

local function configured_preference(capability, opts)
    if type(opts) == "table" and type(opts.provider) == "string" and opts.provider ~= "" then
        return opts.provider
    end
    local envKey = "GCPKG_PROVIDER_" .. tostring(capability):upper():gsub("[^%w]", "_")
    local ev = gcpkg.sys and gcpkg.sys.getenv and gcpkg.sys.getenv(envKey)
    if type(ev) == "string" and ev ~= "" then return ev end
    local okCfg, cfgMod = pcall(require, "gcpkg.config")
    if okCfg and cfgMod and type(cfgMod.read) == "function" then
        local okR, doc = pcall(cfgMod.read)
        if okR and type(doc) == "table" and type(doc.providers) == "table" then
            local pref = doc.providers[capability]
            if type(pref) == "string" and pref ~= "" then return pref end
        end
    end
    return nil
end

--- Return all loaded providers for `capability`, sorted by effective priority (highest first).
function M.all(capability, opts)
    opts = opts or {}
    local reg = load_registry(opts.roots)
    local byName = {}
    for _, entry in ipairs(reg[capability] or {}) do
        local ok, mod = pcall(load_entry, entry)
        if ok and type(mod) == "table" and not byName[mod.name] then
            byName[mod.name] = mod
        end
    end
    for name, mod in pairs(M._dynamic[capability] or {}) do
        byName[name] = mod
    end

    local pref = configured_preference(capability, opts)
    local list = {}
    for _, mod in pairs(byName) do
        local prio = tonumber(mod.priority) or 50
        if type(mod.effective_priority) == "function" then
            local okP, ep = pcall(mod.effective_priority, opts)
            if okP and tonumber(ep) then prio = tonumber(ep) end
        end
        if pref and mod.name == pref then
            prio = prio + 10000
        end
        list[#list + 1] = { mod = mod, prio = prio }
    end
    table.sort(list, function(a, b)
        if a.prio ~= b.prio then return a.prio > b.prio end
        return tostring(a.mod.name) < tostring(b.mod.name)
    end)
    local out = {}
    for i, item in ipairs(list) do out[i] = item.mod end
    return out
end

--- Select the highest-priority available provider for `capability` (optionally matching `predicate(mod)`).
function M.select(capability, opts, predicate)
    opts = opts or {}
    for _, mod in ipairs(M.all(capability, opts)) do
        local avail = true
        if type(mod.available) == "function" then
            local okA, res = pcall(mod.available, opts)
            avail = okA and res == true
        end
        if avail then
            if not predicate or predicate(mod) then
                return mod
            end
        end
    end
    return nil
end

--- Collect all unique plugins across all capabilities that implement a given hook (e.g. `proxy_env`, `proxy_probe`).
function M.with_hook(hookName, opts)
    opts = opts or {}
    local reg = load_registry(opts.roots)
    local seen, out = {}, {}
    local function consider(mod)
        if type(mod) == "table" and type(mod[hookName]) == "function" and not seen[mod] then
            seen[mod] = true
            out[#out + 1] = mod
        end
    end
    for _, cap in ipairs(util.keys(reg)) do
        for _, mod in ipairs(M.all(cap, opts)) do
            consider(mod)
        end
    end
    for _, cap in ipairs(util.keys(M._dynamic)) do
        for _, name in ipairs(util.keys(M._dynamic[cap])) do
            consider(M._dynamic[cap][name])
        end
    end
    return out
end

--- Strip known archive extensions using all registered `extractor` plugins.
function M.strip_archive_ext(filename, opts)
    local s = tostring(filename or "")
    local low = s:lower()
    local exts = {}
    for _, ex in ipairs(M.all("extractor", opts)) do
        for _, ext in ipairs(ex.extensions or {}) do
            exts[#exts + 1] = tostring(ext):lower()
        end
    end
    table.sort(exts, function(a, b) return #a > #b end)
    for _, ext in ipairs(exts) do
        if #low > #ext and low:sub(-#ext) == ext then
            return s:sub(1, #s - #ext)
        end
    end
    return s
end

return M
