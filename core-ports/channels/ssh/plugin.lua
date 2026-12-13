-- SSH remote store transfer & remote ABI probe plugin (`core-ports/channels/ssh/plugin.lua`).
local M = {}

function M.activate(bus, dir, portId)
    local mod = gcpkg.sys.loadchunk(dir .. "/provider.lua")
    bus.register_service("remote_transfer", "ssh", mod, { priority = 100, port_id = portId, port_dir = dir })
end

return M
