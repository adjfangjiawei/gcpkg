-- Active dual-contract use.lua for zero-recompile umbrella (Boundary #76)
local util = require("gcpkg.util")
local function prepend(env, key, val)
    if not val or val == "" then return end
    local sep = util.path_sep()
    env[key] = (env[key] and env[key] ~= "") and (val .. sep .. env[key]) or val
end
return {
    consume = function(ctx, env, m)
        m = m or (ctx and ctx.manifest) or {}
        if not m.prefix then return end
        prepend(env, "CMAKE_PREFIX_PATH", m.prefix)
    end,
    activate = function() end,
}
