-- Active dual-contract use.lua for CLI tool (Boundary #76: zero static values, zero dev-var leak!)
local util = require("gcpkg.util")
local function expose_tools(ctx, env, m)
    if not m then return end
    util.prepend(env, "PATH", m.binaries)
    if ctx then util.merge_into(ctx.tools, m.bin_map) end
end
return {
    consume = function(ctx, env, m)
        m = m or (ctx and ctx.manifest) or {}
        expose_tools(ctx, env, m)
    end,
    activate = function(ctx, env, m)
        m = m or (ctx and ctx.manifest) or {}
        expose_tools(ctx, env, m)
    end,
}
