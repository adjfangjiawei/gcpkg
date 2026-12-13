-- Core source-acquisition plugin port (`core-ports/plugins/source-acquire/build.lua`).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "plugins/source-acquire",
    version = "1.0.0",
    build = function(ctx)
        local dst = util.join(ctx.prefix, "share", "gcpkg-plugins", "source-acquire")
        fs.mkdirs(dst)
        for _, f in ipairs({ "plugin.lua", "providers.lua", "net.lua", "version.lua", "git.lua" }) do
            local src = util.join(ctx.port_dir, f)
            if fs.isfile(src) then fs.copy(src, util.join(dst, f)) end
        end
        return {}
    end,
}
