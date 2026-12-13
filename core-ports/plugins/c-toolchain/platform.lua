-- gcpkg.platform -- OS platform plugin dispatcher backed 100% by `gcpkg.bus`.
--
-- ZERO static `platforms.yaml`! Each OS platform port (`core-ports/platforms/<os>/`)
-- actively registers its `platform` and `binary_inspector` services via `plugin.lua`.
local bus = require("gcpkg.bus")

local M = { _active = nil }

function M.reset()
    M._active = nil
end

local function all_platforms(roots)
    if roots then bus.activate_roots(roots) end
    return bus.service_entries("platform")
end

function M.resolve_id(rawOs, roots)
    local key = tostring(rawOs or (gcpkg and gcpkg.sys and gcpkg.sys.os and gcpkg.sys.os()) or ""):lower()
    for _, entry in ipairs(all_platforms(roots)) do
        local impl = entry.impl
        if entry.name == key or (impl and impl.id == key) then
            return entry.name
        end
        for _, a in ipairs((impl and impl.aliases) or {}) do
            if tostring(a):lower() == key then return entry.name end
        end
    end
    return key
end

function M.id(roots)
    local p = M.current(roots)
    return (p and p.id) or M.resolve_id(nil, roots)
end

function M.load(osName, roots)
    if roots then bus.activate_roots(roots) end
    local id = M.resolve_id(osName, roots)
    local impl = bus.service("platform", id)
    if impl then return impl end
    return bus.select_service("platform")
end

function M.current(roots)
    if M._active then return M._active end
    local mod = bus.select_service("platform") or M.load(nil, roots)
    if mod then M._active = mod end
    return mod
end

function M.binary(osName, roots)
    if roots then bus.activate_roots(roots) end
    if osName then
        local id = M.resolve_id(osName, roots)
        local impl = bus.service("binary_inspector", id)
        if impl then return impl end
    end
    return bus.select_service("binary_inspector")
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
