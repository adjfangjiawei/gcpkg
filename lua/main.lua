-- main.lua -- Pure Microkernel Entrypoint.
--
-- Red Line 2 invariant:
--   NEVER calls `bus.activate_roots()` or loads any uninstalled `plugin.lua`!
--   An empty store activates ZERO plugins.
local cli = require("gcpkg.cli")
local log = require("gcpkg.log")

local M = {}

function M.run(args)
    local ok, res = xpcall(function()
        return cli.main(args or gcpkg.args or {})
    end, function(err)
        local msg = tostring(err)
        if gcpkg.sys.getenv("GCPKG_DEBUG") and type(debug) == "table" and type(debug.traceback) == "function" then
            return debug.traceback(msg, 2)
        end
        return msg
    end)

    if not ok then
        log.error(res)
        return 1
    end

    return type(res) == "number" and res or 0
end

return M
