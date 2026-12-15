-- Dual-contract use.lua for ninja CLI/meta port (exposes PATH cleanly in consume & activate, zero dev vars in activate!).
local util = require("gcpkg.util")
local function prepend(env, key, val)
    if not val or val == "" then return end
    local sep = util.path_sep()
    env[key] = (env[key] and env[key] ~= "") and (val .. sep .. env[key]) or val
end
local function expose(ctx, env, m)
    m = m or (ctx and ctx.manifest) or {}
    local binDir = (m.binaries and m.binaries[1]) or (m.prefix and util.join(m.prefix, "bin"))
    prepend(env, "PATH", binDir)
end
return {
    consume = function(ctx, env, m) expose(ctx, env, m) end,
    activate = function(ctx, env, m) expose(ctx, env, m) end,
}
