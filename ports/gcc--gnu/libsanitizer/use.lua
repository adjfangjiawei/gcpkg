-- Active dual-contract use.lua for library/header atom (§9.2: zero dev-var leak in activate).
local util = require("gcpkg.util")
return {
    consume = function(ctx, env, m)
        m = m or (ctx and ctx.manifest) or {}
        return { includes = m.includes or {}, libdirs = m.libdirs or {}, runtime_libdirs = m.runtime_libdirs or {}, libs = m.libs or {} }
    end,
    activate = function(ctx, env, m) end,
}
