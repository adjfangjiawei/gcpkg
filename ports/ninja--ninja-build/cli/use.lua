-- Dual-contract use.lua for ninja CLI/meta port (exposes PATH cleanly in consume & activate, zero dev vars in activate!).
local util = require("gcpkg.util")
local function expose(ctx, env, m)
    m = m or (ctx and ctx.manifest) or {}
    local binDir = (m.binaries and m.binaries[1]) or (m.prefix and util.join(m.prefix, "bin"))
    util.prepend(env, "PATH", binDir)
end
return {
    consume = function(ctx, env, m) expose(ctx, env, m) end,
    activate = function(ctx, env, m) expose(ctx, env, m) end,
}
