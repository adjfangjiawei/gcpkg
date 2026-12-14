-- Dual-contract use.lua for Stage-0 tool/compiler port (Boundary #76 / Red Line 5).
-- Exports ONLY runtime PATH + ctx.tools from manifest.bin_map (zero dev-var leak in activate!).
local util = require("gcpkg.util")

local function prepend(env, key, val)
    if not val or val == "" then return end
    local sep = util.path_sep()
    env[key] = (env[key] and env[key] ~= "") and (val .. sep .. env[key]) or val
end

local function expose_runtime(ctx, env, m)
    if not m then return end
    for _, b in ipairs(m.binaries or {}) do
        if type(b) == "string" and b ~= "" then prepend(env, "PATH", b) end
    end
    if ctx and type(ctx.tools) == "table" and type(m.bin_map) == "table" then
        for name, binPath in pairs(m.bin_map) do
            if type(binPath) == "string" and binPath ~= "" then ctx.tools[name] = binPath end
        end
    end
end

return {
    consume = function(ctx, env, m)
        m = m or (ctx and ctx.manifest) or {}
        expose_runtime(ctx, env, m)
        return {
            binaries = m.binaries or {},
            bin_map = m.bin_map or {},
            includes = m.includes or {},
            libdirs = m.libdirs or {},
            libs = m.libs or {},
        }
    end,
    activate = function(ctx, env, m)
        m = m or (ctx and ctx.manifest) or {}
        expose_runtime(ctx, env, m)
    end,
}
