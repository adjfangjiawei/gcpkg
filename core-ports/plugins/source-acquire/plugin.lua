-- Core source-acquisition plugin activation (`core-ports/plugins/source-acquire/plugin.lua`).
local M = {}

function M.activate(bus, dir, portId)
    bus.register_module("gcpkg.providers", dir .. "/providers.lua", dir)
    bus.register_module("gcpkg.net", dir .. "/net.lua", dir)
    bus.register_module("gcpkg.version", dir .. "/version.lua", dir)
    bus.register_module("gcpkg.git", dir .. "/git.lua", dir)
end

return M
