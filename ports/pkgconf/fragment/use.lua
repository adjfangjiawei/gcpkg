-- Dual-contract use.lua for pkgconf library/config atom (consume exports CPATH/LIBRARY_PATH; activate leaks ZERO dev vars!).
local util = require("gcpkg.util")
local function prepend(env, key, val)
    if not val or val == "" then return end
    local sep = util.path_sep()
    env[key] = (env[key] and env[key] ~= "") and (val .. sep .. env[key]) or val
end
return {
    consume = function(ctx, env, m)
        m = m or (ctx and ctx.manifest) or {}
        for _, inc in ipairs(m.includes or {}) do prepend(env, "CPATH", inc) end
        for _, ld in ipairs(m.libdirs or {}) do prepend(env, "LIBRARY_PATH", ld) end
        return { includes = m.includes or {}, libdirs = m.libdirs or {}, libs = m.libs or {} }
    end,
    activate = function() end,
}
