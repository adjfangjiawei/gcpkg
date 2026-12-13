-- Core recipe-engine plugin port (`core-ports/plugins/recipe-engine/build.lua`).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "plugins/recipe-engine",
    version = "1.0.0",
    build = function(ctx)
        local dst = util.join(ctx.prefix, "share", "gcpkg-plugins", "recipe-engine")
        fs.mkdirs(dst)
        for _, f in ipairs({
            "plugin.lua", "features.yaml", "options_schema.yaml",
            "port.lua", "recipe.lua", "options.lua", "atomic.lua",
            "port_helpers.lua", "build_rules.lua", "channels.lua", "backends.lua",
            "detect.lua", "inner.lua",
        }) do
            local src = util.join(ctx.port_dir, f)
            if fs.isfile(src) then fs.copy(src, util.join(dst, f)) end
        end
        return {}
    end,
}
