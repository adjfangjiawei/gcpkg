-- Active dual-contract use.lua for zero-recompile umbrella (Boundary #76)
local util = require("gcpkg.util")
return {
    consume = function(ctx, env, m)
        m = m or (ctx and ctx.manifest) or {}
        if not m.prefix then return end
        util.prepend(env, "CMAKE_PREFIX_PATH", m.prefix)
    end,
    activate = function() end,
}
