-- Archive extractor capability plugin (`core-ports/toolchains/tar--gnu/plugin.lua`).
local M = {}

function M.activate(bus, dir, portId)
    local function reg(name, file, prio)
        local mod = gcpkg.sys.loadchunk(dir .. "/" .. file)
        bus.register_service("extractor", name, mod, { priority = prio, port_id = portId, port_dir = dir })
    end
    reg("tar", "provider.lua", 100)
    reg("unzip", "unzip_provider.lua", 100)
    reg("builtin-archive", "builtin_archive.lua", 80)
end

return M
