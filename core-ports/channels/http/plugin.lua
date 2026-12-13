-- HTTP downloader & SHA-256 hasher capability plugin (`core-ports/channels/http/plugin.lua`).
local M = {}

function M.activate(bus, dir, portId)
    local function reg(cat, name, file, prio)
        local mod = gcpkg.sys.loadchunk(dir .. "/" .. file)
        bus.register_service(cat, name, mod, { priority = prio, port_id = portId, port_dir = dir })
    end
    reg("hasher", "builtin-sha256", "builtin_sha256.lua", 100)
    reg("hasher", "sha256sum", "sha256sum_provider.lua", 10)
    reg("downloader", "curl", "curl_provider.lua", 100)
    reg("downloader", "builtin-http", "builtin_http.lua", 80)
end

return M
