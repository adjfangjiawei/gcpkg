local util = require("gcpkg.util")
local function expose(ctx, env, m)
    if not m then return end
    util.prepend(env, "PATH", m.binaries)
    if ctx and type(ctx.tools) == "table" and type(m.bin_map) == "table" then
        for k, v in pairs(m.bin_map) do ctx.tools[k] = v end
    end
end
return {
    consume = function(ctx, env, m)
        m = m or (ctx and ctx.manifest) or {}
        expose(ctx, env, m)
        return { binaries = m.binaries or {}, bin_map = m.bin_map or {} }
    end,
    activate = function(ctx, env, m)
        m = m or (ctx and ctx.manifest) or {}
        expose(ctx, env, m)
    end,
}
