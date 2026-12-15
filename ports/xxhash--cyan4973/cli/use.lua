-- Active dual-contract use.lua for CLI tool (Boundary #76: zero static values, zero dev-var leak!)
local util = require("gcpkg.util")
local function prepend(env, key, val)
    if not val or val == "" then return end
    local sep = util.path_sep()
    env[key] = (env[key] and env[key] ~= "") and (val .. sep .. env[key]) or val
end
local function expose_tools(ctx, env, m)
    if not m then return end
    for _, b in ipairs(m.binaries or {}) do prepend(env, "PATH", b) end
    if ctx and type(ctx.tools) == "table" and type(m.bin_map) == "table" then
        for name, binPath in pairs(m.bin_map) do
            if type(binPath) == "string" and binPath ~= "" then ctx.tools[name] = binPath end
        end
    end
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
