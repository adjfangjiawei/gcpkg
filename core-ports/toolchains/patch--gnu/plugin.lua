-- Source patcher capability plugin (`core-ports/toolchains/patch--gnu/plugin.lua`).
local M = {}

function M.activate(bus, dir, portId)
    local mod = gcpkg.sys.loadchunk(dir .. "/provider.lua")
    bus.register_service("patcher", "patch", mod, { priority = 100, port_id = portId, port_dir = dir })
end

return M
