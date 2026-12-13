-- Binary relocator capability plugin (`core-ports/toolchains/patchelf--nixos/plugin.lua`).
local M = {}

function M.activate(bus, dir, portId)
    local prev = _G.GCPKG_PORT_DIR
    _G.GCPKG_PORT_DIR = dir
    local mod = gcpkg.sys.loadchunk(dir .. "/relocator.lua")
    _G.GCPKG_PORT_DIR = prev
    bus.register_service("relocator", mod.name or "patchelf", mod, { priority = tonumber(mod.priority) or 100, port_id = portId, port_dir = dir })
end

return M
