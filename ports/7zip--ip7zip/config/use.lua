-- Active `use.lua` for `ports/7zip--ip7zip/config`: exports normalized C/CPP header include paths.
local util = require("gcpkg.util")
return {
    activate = function(ctx, env, m)
        if not m or not m.prefix then return end
        local priv = util.join(m.prefix, "share", "7zip-internal")
        local sep = util.path_sep()
        env.CPATH = (env.CPATH and env.CPATH ~= "") and (priv .. sep .. env.CPATH) or priv
    end,
}
