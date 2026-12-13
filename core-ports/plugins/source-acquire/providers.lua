-- gcpkg.providers -- Pluggable capability provider facade backed 100% by `gcpkg.bus`.
--
-- ZERO static `providers.yaml` lookup tables! Every concrete capability provider
-- (`downloader`, `hasher`, `extractor`, `vcs`, `patcher`, `relocator`,
-- `remote_transfer`, ...) is registered dynamically by its owning plugin port's
-- `plugin.lua` via `bus.register_service(category, name, impl, opts)`.
local bus = require("gcpkg.bus")
local M = {}

function M.reset()
    -- Bus manages service lifecycle; keep method for backwards compatibility.
end

function M.register(capability, name, provider, opts)
    assert(type(provider) == "table", "providers.register: provider must be a table")
    provider.name = provider.name or name
    return bus.register_service(capability, name, provider, opts)
end

function M.all(capability, opts)
    if opts and opts.roots then bus.activate_roots(opts.roots) end
    return bus.services(capability, opts)
end

function M.select(capability, opts, predicate)
    if opts and opts.roots then bus.activate_roots(opts.roots) end
    return bus.select_service(capability, opts, predicate)
end

function M.with_hook(hookName, opts)
    if opts and opts.roots then bus.activate_roots(opts.roots) end
    return bus.services_with_method(hookName, opts)
end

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
