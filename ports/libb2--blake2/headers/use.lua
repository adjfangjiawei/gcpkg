-- Active dual-contract use.lua for L0 header atom (Boundary #76: zero dev-var leak in activate!)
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
        for _, inc in ipairs(m.includes or {}) do prepend(env, "CPATH", inc) end
        prepend(env, "PKG_CONFIG_PATH", util.join(m.prefix, "lib", "pkgconfig"))
        prepend(env, "CMAKE_PREFIX_PATH", m.prefix)
    end,
    activate = function() end,
}
