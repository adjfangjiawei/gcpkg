-- Core workspace & project plugin port (`core-ports/plugins/workspace/build.lua`).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "plugins/workspace",
    version = "1.0.0",
    build = function(ctx)
        local dst = util.join(ctx.prefix, "share", "gcpkg-plugins", "workspace")
        fs.mkdirs(dst)
        for _, f in ipairs({ "plugin.lua", "features.yaml", "templates.yaml", "project.lua", "workspace.lua", "managed.lua", "meta.lua" }) do
            local src = util.join(ctx.port_dir, f)
            if fs.isfile(src) then fs.copy(src, util.join(dst, f)) end
        end
        return {}
    end,
}
