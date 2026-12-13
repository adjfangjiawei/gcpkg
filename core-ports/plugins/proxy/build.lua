-- Core proxy plugin port (`core-ports/plugins/proxy/build.lua`).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "plugins/proxy",
    version = "1.0.0",
    build = function(ctx)
        local dst = util.join(ctx.prefix, "share", "gcpkg-plugins", "proxy")
        fs.mkdirs(dst)
        for _, f in ipairs({ "plugin.lua", "features.yaml", "proxy.lua" }) do
            local src = util.join(ctx.port_dir, f)
            if fs.isfile(src) then fs.copy(src, util.join(dst, f)) end
        end
        return {}
    end,
}
