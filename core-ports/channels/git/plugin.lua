-- Git VCS capability plugin (`core-ports/channels/git/plugin.lua`).
local M = {}

function M.activate(bus, dir, portId)
    local prev = _G.GCPKG_PORT_DIR
    _G.GCPKG_PORT_DIR = dir
    local mod = gcpkg.sys.loadchunk(dir .. "/provider.lua")
    _G.GCPKG_PORT_DIR = prev
    bus.register_service("vcs", mod.name or "git", mod, { priority = tonumber(mod.priority) or 100, port_id = portId, port_dir = dir })
end

return M
