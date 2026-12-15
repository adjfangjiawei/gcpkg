-- Active dual-contract use.lua for header-only C++ port (Boundary #76: zero dev-var leak in activate!)
local util = require("gcpkg.util")
return {
    consume = function(ctx, env, m)
        m = m or (ctx and ctx.manifest) or {}
        if not m.prefix then return end
        util.prepend(env, "CPATH", m.includes)
        util.prepend(env, "PKG_CONFIG_PATH", util.join(m.prefix, "lib", "pkgconfig"))
        util.prepend(env, "CMAKE_PREFIX_PATH", m.prefix)
    end,
    activate = function() end,
}
