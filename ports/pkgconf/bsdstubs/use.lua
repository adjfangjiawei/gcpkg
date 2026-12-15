-- Dual-contract use.lua for pkgconf library/config atom (consume exports CPATH/LIBRARY_PATH; activate leaks ZERO dev vars!).
local util = require("gcpkg.util")
return {
    consume = function(ctx, env, m)
        m = m or (ctx and ctx.manifest) or {}
        util.prepend(env, "CPATH", m.includes)
        util.prepend(env, "LIBRARY_PATH", m.libdirs)
        return { includes = m.includes or {}, libdirs = m.libdirs or {}, libs = m.libs or {} }
    end,
    activate = function() end,
}
