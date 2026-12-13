-- gcpkg.git -- Pure microkernel VCS capability dispatcher.
--
-- Microkernel contract:
--   Contains ZERO hardcoded VCS executables, CLI flags, repository metadata
--   filenames, or OS askpass paths. Every VCS operation delegates dynamically
--   to the active `vcs` provider plugin registered in `gcpkg.providers`
--   (default: `core-ports/channels/git/provider.lua`, freely swappable with
--   any other VCS or compiled `.so` plugin).
local providers = require("gcpkg.providers")

local M = {}

function M.provider(opts)
    local p = providers.select("vcs", opts)
    if not p then
        error("gcpkg.vcs: no available VCS provider plugin registered")
    end
    return p
end

function M.available(opts)
    return providers.select("vcs", opts) ~= nil
end

return setmetatable(M, {
    __index = function(_, method)
        return function(...)
            local p = M.provider()
            local fn = p[method]
            if type(fn) ~= "function" then
                error("VCS provider '" .. tostring(p.name) .. "' does not implement '" .. tostring(method) .. "'")
            end
            return fn(...)
        end
    end,
})
