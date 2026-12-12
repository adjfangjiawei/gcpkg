-- gcpkg.platform -- Pure microkernel OS platform plugin loader & dispatcher.
--
-- Microkernel boundary: ZERO hardcoded OS names, path separators, root rules,
-- executable suffixes, shell wrappers, or binary format parsers live here.
-- All platform-specific behavior is loaded dynamically from
-- `core-ports/platforms/<os>/{platform.lua, probe.lua, binary.lua}` declared
-- in `core-ports/platforms/platforms.yaml`.
local M = {
    _cache = {},
    _binCache = {},
    _probeCache = {},
    _regCache = {},
    _active = nil,
}

local function raw_join(a, b)
    a = tostring(a or ""):gsub("[/\\]+$", "")
    b = tostring(b or ""):gsub("^[/\\]+", "")
    if a == "" then return b end
    if b == "" then return a end
    return a .. "/" .. b
end

local function bootstrap_roots(explicitRoots)
    local out, seen = {}, {}
    local function add(r)
        if type(r) == "string" and r ~= "" and not seen[r] then
            seen[r] = true
            out[#out + 1] = r
        end
    end
    for _, r in ipairs(explicitRoots or {}) do add(r) end
    if gcpkg and gcpkg.sys then
        local envR = gcpkg.sys.getenv and gcpkg.sys.getenv("GCPKG_PORTS_DIR")
        if type(envR) == "string" and envR ~= "" then add(envR) end
        local share = (gcpkg.sys.share and gcpkg.sys.share()) or gcpkg.share
        if type(share) == "string" and share ~= "" then
            add(raw_join(share, "core-ports"))
            add(raw_join(share, "ports"))
        end
        local cwd = gcpkg.sys.cwd and gcpkg.sys.cwd()
        if type(cwd) == "string" and cwd ~= "" then
            add(raw_join(cwd, "core-ports"))
            add(raw_join(cwd, "ports"))
        end
    end
    return out
end

local function load_registry(roots)
    local search = bootstrap_roots(roots)
    local key = table.concat(search, "|")
    if M._regCache[key] then return M._regCache[key] end
    local reg = { platforms = {}, aliases = {}, roots = search }
    for _, root in ipairs(search) do
        local p = raw_join(raw_join(root, "platforms"), "platforms.yaml")
        if gcpkg and gcpkg.sys and gcpkg.sys.isfile(p) then
            local ok, doc = pcall(gcpkg.sys.yaml_parse_file, p)
            if ok and type(doc) == "table" and type(doc.platforms) == "table" then
                for id, entry in pairs(doc.platforms) do
                    if type(entry) == "table" and not reg.platforms[id] then
                        reg.platforms[id] = {
                            id = id,
                            dir = raw_join(root, entry.port or ("platforms/" .. id)),
                            aliases = entry.aliases or { id },
                        }
                        reg.aliases[tostring(id):lower()] = id
                        for _, a in ipairs(entry.aliases or {}) do
                            reg.aliases[tostring(a):lower()] = id
                        end
                    end
                end
            end
        end
    end
    M._regCache[key] = reg
    return reg
end

local function load_subfile(dir, filename)
    local path = raw_join(dir, filename)
    if not (gcpkg and gcpkg.sys and gcpkg.sys.isfile(path)) then
        return nil
    end
    local prevDir = _G.GCPKG_PORT_DIR
    _G.GCPKG_PORT_DIR = dir
    local ok, mod = pcall(gcpkg.sys.loadchunk, path)
    _G.GCPKG_PORT_DIR = prevDir
    if not ok then error(mod, 0) end
    return type(mod) == "table" and mod or nil
end

function M.reset()
    M._cache = {}
    M._binCache = {}
    M._probeCache = {}
    M._regCache = {}
    M._active = nil
end

function M.resolve_id(rawOs, roots)
    local reg = load_registry(roots)
    local key = tostring(rawOs or (gcpkg and gcpkg.sys and gcpkg.sys.os and gcpkg.sys.os()) or ""):lower()
    if reg.aliases[key] then return reg.aliases[key] end
    return key
end

function M.id(roots)
    local p = M.current(roots)
    return (p and p.id) or M.resolve_id(nil, roots)
end

function M.load(osName, roots)
    local reg = load_registry(roots)
    local id = M.resolve_id(osName, roots)
    if M._cache[id] then return M._cache[id] end
    local entry = reg.platforms[id]
    if not entry then
        for _, e in pairs(reg.platforms) do entry = e; break end
    end
    if not entry then return nil end
    local mod = load_subfile(entry.dir, "platform.lua")
    if mod then
        mod._dir = entry.dir
        M._cache[id] = mod
    end
    return mod
end

function M.current(roots)
    if M._active then return M._active end
    local mod = M.load(nil, roots)
    if mod then M._active = mod end
    return mod
end

function M.probe_plugin(osName, roots)
    local reg = load_registry(roots)
    local id = M.resolve_id(osName, roots)
    if M._probeCache[id] then return M._probeCache[id] end
    local entry = reg.platforms[id]
    if not entry then return nil end
    local mod = load_subfile(entry.dir, "probe.lua")
    if mod then M._probeCache[id] = mod end
    return mod
end

function M.binary(osName, roots)
    local reg = load_registry(roots)
    local id = M.resolve_id(osName, roots)
    if M._binCache[id] then return M._binCache[id] end
    local entry = reg.platforms[id]
    if not entry then return nil end
    local mod = load_subfile(entry.dir, "binary.lua")
    if mod then M._binCache[id] = mod end
    return mod
end

function M.call(method, ...)
    local p = M.current()
    if p and type(p[method]) == "function" then
        return p[method](...)
    end
    return nil
end

function M.field(name, default)
    local p = M.current()
    if p and p[name] ~= nil then return p[name] end
    return default
end

return M
