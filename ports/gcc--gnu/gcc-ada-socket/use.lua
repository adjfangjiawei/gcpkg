-- Active dual-contract use.lua (consume=dev/build, activate=runtime only; ZERO static values!)
local util = require("gcpkg.util")
return {
    consume = function(ctx, env, m)
        m = m or (ctx and ctx.manifest) or {}
        if not m.prefix then return end
        util.prepend(env, "CPATH", m.includes)
        util.prepend(env, "LIBRARY_PATH", m.libdirs)
    end,
    activate = function(ctx, env, m)
        m = m or (ctx and ctx.manifest) or {}
        if not m.prefix then return end
        if m.linkage == "shared" or m.scope == "system" then
            local key = "LD_LIBRARY_PATH"
            util.prepend(env, key, m.libdirs)
        end
    end,
}
